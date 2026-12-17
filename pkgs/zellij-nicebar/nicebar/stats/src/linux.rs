use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::thread;
use std::time::{Duration, Instant};

use nicebar_core::sample::{Gpu, Sample, Ticks, mean};

const NVIDIA_SMI_LIMIT: Duration = Duration::from_secs(1);
const CHILD_POLL: Duration = Duration::from_millis(10);

pub fn sample() -> Sample {
    Sample {
        cpu: cpu(),
        mem: memory(),
        gpu: gpu(),
    }
}

fn cpu() -> Option<Ticks> {
    parse_cpu(&fs::read_to_string("/proc/stat").ok()?)
}

fn parse_cpu(stat: &str) -> Option<Ticks> {
    let ticks = stat.lines().next()?.strip_prefix("cpu ")?;
    // user nice system idle iowait irq softirq steal; guest time is already
    // counted in user and nice.
    let ticks: Vec<u64> = ticks
        .split_whitespace()
        .take(8)
        .map(str::parse)
        .collect::<Result<_, _>>()
        .ok()?;
    Some(Ticks {
        idle: ticks.get(3)? + ticks.get(4).unwrap_or(&0),
        total: ticks.iter().sum(),
    })
}

fn memory() -> Option<f64> {
    parse_memory(&fs::read_to_string("/proc/meminfo").ok()?)
}

fn parse_memory(meminfo: &str) -> Option<f64> {
    let kib = |field: &str| {
        meminfo
            .lines()
            .find_map(|line| line.strip_prefix(field))?
            .trim()
            .strip_suffix("kB")?
            .trim()
            .parse::<f64>()
            .ok()
    };
    let total = kib("MemTotal:")?;
    let available = kib("MemAvailable:")?;
    Some((total - available) / total * 100.0)
}

fn gpu() -> Option<Gpu> {
    mean(drm().chain(nvidia()))
        .map(Gpu::Percent)
        .or_else(|| xe().map(Gpu::Ticks))
}

fn cards() -> impl Iterator<Item = PathBuf> {
    let is_card = |name: &str| {
        name.strip_prefix("card")
            .is_some_and(|n| !n.is_empty() && n.bytes().all(|b| b.is_ascii_digit()))
    };
    fs::read_dir("/sys/class/drm")
        .into_iter()
        .flatten()
        .flatten()
        .filter(move |entry| is_card(&entry.file_name().to_string_lossy()))
        .map(|entry| entry.path().join("device"))
}

fn subdirs(dir: PathBuf, prefix: &'static str) -> impl Iterator<Item = PathBuf> {
    fs::read_dir(dir)
        .into_iter()
        .flatten()
        .flatten()
        .filter(move |entry| entry.file_name().to_string_lossy().starts_with(prefix))
        .map(|entry| entry.path())
}

/// amdgpu (and some other DRM drivers) expose utilization in sysfs.
fn drm() -> impl Iterator<Item = f64> {
    cards().filter_map(|device| {
        fs::read_to_string(device.join("gpu_busy_percent"))
            .ok()?
            .trim()
            .parse()
            .ok()
    })
}

/// xe's engine counters are perf events, which need CAP_PERFMON, so the time
/// its render GTs spend out of the C6 power state stands in for busy time.
/// Residency keeps accruing through suspend, which CLOCK_MONOTONIC skips, so
/// the two counters are only comparable as differences between readings.
fn xe() -> Option<Ticks> {
    let idle_ms: Vec<u64> = cards()
        .flat_map(|device| subdirs(device, "tile"))
        .flat_map(|tile| subdirs(tile, "gt"))
        .map(|gt| gt.join("gtidle"))
        .filter(|gtidle| {
            fs::read_to_string(gtidle.join("name")).is_ok_and(|name| name.trim().ends_with("-rc"))
        })
        .filter_map(|gtidle| {
            fs::read_to_string(gtidle.join("idle_residency_ms"))
                .ok()?
                .trim()
                .parse()
                .ok()
        })
        .collect();
    if idle_ms.is_empty() {
        return None;
    }
    Some(Ticks {
        idle: idle_ms.iter().sum(),
        total: monotonic_ms()? * idle_ms.len() as u64,
    })
}

fn monotonic_ms() -> Option<u64> {
    let mut now = libc::timespec {
        tv_sec: 0,
        tv_nsec: 0,
    };
    // SAFETY: `now` is a valid timespec for clock_gettime to fill.
    if unsafe { libc::clock_gettime(libc::CLOCK_MONOTONIC, &mut now) } != 0 {
        return None;
    }
    let secs = u64::try_from(now.tv_sec).ok()?;
    let nanos = u64::try_from(now.tv_nsec).ok()?;
    Some(secs * 1000 + nanos / 1_000_000)
}

/// NVIDIA has no sysfs counter; its tool is used when the driver is loaded. A
/// wedged GPU can hang the tool, which would stall every later sample.
fn nvidia() -> Vec<f64> {
    if !Path::new("/proc/driver/nvidia/version").exists() {
        return Vec::new();
    }
    let mut command = Command::new("nvidia-smi");
    command.args([
        "--query-gpu=utilization.gpu",
        "--format=csv,noheader,nounits",
    ]);
    let Some(stdout) = output_within(&mut command, NVIDIA_SMI_LIMIT) else {
        return Vec::new();
    };
    String::from_utf8_lossy(&stdout)
        .lines()
        .filter_map(|line| line.trim().parse().ok())
        .collect()
}

/// A child stuck in the kernel outlives SIGKILL, so it is killed but never
/// waited for. Output is read only after exit, so it must fit a pipe's buffer.
fn output_within(command: &mut Command, limit: Duration) -> Option<Vec<u8>> {
    let mut child = command
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .ok()?;
    let deadline = Instant::now() + limit;
    while child.try_wait().ok()?.is_none() {
        if Instant::now() >= deadline {
            let _ = child.kill();
            return None;
        }
        thread::sleep(CHILD_POLL);
    }
    let output = child.wait_with_output().ok()?;
    output.status.success().then_some(output.stdout)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cpu_idle_counts_iowait_and_total_stops_before_guest_time() {
        let stat = "cpu  100 20 30 400 50 6 7 8 9 10\ncpu0 1 2 3 4 5 6 7 8 9 10\n";
        assert_eq!(
            parse_cpu(stat),
            Some(Ticks {
                idle: 450,
                total: 621,
            })
        );
    }

    #[test]
    fn cpu_without_an_idle_column_or_aggregate_line_is_unknown() {
        assert_eq!(parse_cpu("cpu  1 2 3\n"), None);
        assert_eq!(parse_cpu("cpu0 1 2 3 4\n"), None);
        assert_eq!(parse_cpu("cpu  1 2 x 4\n"), None);
        assert_eq!(parse_cpu(""), None);
    }

    #[test]
    fn memory_is_the_share_not_available() {
        let meminfo =
            "MemTotal:        1000 kB\nMemFree:          100 kB\nMemAvailable:     250 kB\n";
        assert_eq!(parse_memory(meminfo), Some(75.0));
    }

    #[test]
    fn memory_without_available_is_unknown() {
        assert_eq!(
            parse_memory("MemTotal:        1000 kB\nMemFree:          100 kB\n"),
            None
        );
        assert_eq!(
            parse_memory("MemTotal:        1000\nMemAvailable:     250 kB\n"),
            None
        );
    }

    #[test]
    fn output_within_returns_a_prompt_childs_stdout() {
        let mut command = Command::new("echo");
        command.arg("12");
        assert_eq!(
            output_within(&mut command, Duration::from_secs(5)),
            Some(b"12\n".to_vec())
        );
    }

    #[test]
    fn output_within_gives_up_on_a_failed_or_hung_child() {
        assert_eq!(
            output_within(&mut Command::new("false"), Duration::from_secs(5)),
            None
        );
        let started = Instant::now();
        let mut command = Command::new("sleep");
        command.arg("30");
        assert_eq!(output_within(&mut command, Duration::from_millis(50)), None);
        assert!(started.elapsed() < Duration::from_secs(5));
    }
}
