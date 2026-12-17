use std::fmt;
use std::str::FromStr;

/// Cumulative idle and total time. The helper reports raw counters and the
/// plugin diffs consecutive readings, so the helper never has to sleep between
/// two samples itself.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Ticks {
    pub idle: u64,
    pub total: u64,
}

impl Ticks {
    pub fn usage_since(self, earlier: Ticks) -> Option<f64> {
        let total = self.total.checked_sub(earlier.total).filter(|&t| t > 0)?;
        let idle = self.idle.checked_sub(earlier.idle)?;
        Some(total.saturating_sub(idle) as f64 / total as f64 * 100.0)
    }
}

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Gpu {
    Percent(f64),
    Ticks(Ticks),
}

/// One line of `nicebar-stats` output, e.g. `cpu=8392/9204 mem=63.2 gpu=12.0`
/// or `cpu=8392/9204 mem=63.2 gpu=2090/2400`.
#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub struct Sample {
    pub cpu: Option<Ticks>,
    pub mem: Option<f64>,
    pub gpu: Option<Gpu>,
}

impl fmt::Display for Sample {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let mut fields = Vec::with_capacity(3);
        if let Some(Ticks { idle, total }) = self.cpu {
            fields.push(format!("cpu={idle}/{total}"));
        }
        if let Some(mem) = self.mem {
            fields.push(format!("mem={mem:.1}"));
        }
        match self.gpu {
            Some(Gpu::Percent(gpu)) => fields.push(format!("gpu={gpu:.1}")),
            Some(Gpu::Ticks(Ticks { idle, total })) => fields.push(format!("gpu={idle}/{total}")),
            None => {}
        }
        f.write_str(&fields.join(" "))
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ParseSampleError(String);

impl fmt::Display for ParseSampleError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "malformed stats field `{}`", self.0)
    }
}

impl std::error::Error for ParseSampleError {}

impl FromStr for Sample {
    type Err = ParseSampleError;

    fn from_str(line: &str) -> Result<Self, Self::Err> {
        let mut sample = Sample::default();
        for field in line.split_whitespace() {
            let malformed = || ParseSampleError(field.to_owned());
            let (key, value) = field.split_once('=').ok_or_else(malformed)?;
            let ticks = || {
                let (idle, total) = value.split_once('/').ok_or_else(malformed)?;
                Ok(Ticks {
                    idle: idle.parse().map_err(|_| malformed())?,
                    total: total.parse().map_err(|_| malformed())?,
                })
            };
            match key {
                "cpu" => sample.cpu = Some(ticks()?),
                "mem" => sample.mem = Some(value.parse().map_err(|_| malformed())?),
                "gpu" if value.contains('/') => sample.gpu = Some(Gpu::Ticks(ticks()?)),
                "gpu" => {
                    sample.gpu = Some(Gpu::Percent(value.parse().map_err(|_| malformed())?));
                }
                _ => return Err(malformed()),
            }
        }
        Ok(sample)
    }
}

#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub struct Usage {
    pub cpu: Option<f64>,
    pub mem: Option<f64>,
    pub gpu: Option<f64>,
}

#[derive(Debug, Default)]
pub struct Meter {
    last_cpu: Option<Ticks>,
    last_gpu: Option<Ticks>,
    usage: Usage,
}

impl Meter {
    /// A counter can run backwards between readings (Linux iowait, a wrapped
    /// 32-bit macOS tick count), which leaves that interval unmeasurable, so
    /// the previous usage stands in for it.
    pub fn record(&mut self, sample: Sample) {
        let since = |now: Option<Ticks>, before: Option<Ticks>, previous: Option<f64>| {
            let (now, before) = now.zip(before)?;
            now.usage_since(before).or(previous)
        };
        let (gpu, gpu_ticks) = match sample.gpu {
            Some(Gpu::Percent(percent)) => (Some(percent), None),
            Some(Gpu::Ticks(ticks)) => (
                since(Some(ticks), self.last_gpu, self.usage.gpu),
                Some(ticks),
            ),
            None => (None, None),
        };
        self.usage = Usage {
            cpu: since(sample.cpu, self.last_cpu, self.usage.cpu),
            mem: sample.mem,
            gpu,
        };
        self.last_cpu = sample.cpu;
        self.last_gpu = gpu_ticks;
    }

    pub fn clear(&mut self) {
        *self = Self::default();
    }

    pub fn usage(&self) -> Usage {
        self.usage
    }

    pub fn is_priming(&self) -> bool {
        self.last_cpu.is_some() && self.usage.cpu.is_none()
    }
}

pub fn mean(values: impl IntoIterator<Item = f64>) -> Option<f64> {
    let (sum, count) = values
        .into_iter()
        .fold((0.0, 0u32), |(sum, count), value| (sum + value, count + 1));
    (count > 0).then(|| sum / f64::from(count))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn busy_is_the_share_of_elapsed_time_not_spent_idle() {
        let earlier = Ticks {
            idle: 44_789_290,
            total: 16_263_656,
        };
        let now = Ticks {
            idle: 44_790_040,
            total: 16_264_656,
        };
        assert_eq!(now.usage_since(earlier), Some(25.0));
    }

    #[test]
    fn idle_outrunning_the_clock_reads_as_zero() {
        let earlier = Ticks {
            idle: 1_000,
            total: 1_000,
        };
        let now = Ticks {
            idle: 9_000,
            total: 2_000,
        };
        assert_eq!(now.usage_since(earlier), Some(0.0));
    }

    #[test]
    fn ticks_round_trip_through_the_wire_format() {
        let sample = Sample {
            cpu: Some(Ticks {
                idle: 8392,
                total: 9204,
            }),
            mem: Some(63.2),
            gpu: Some(Gpu::Ticks(Ticks {
                idle: 2090,
                total: 2400,
            })),
        };
        assert_eq!(sample.to_string().parse(), Ok(sample));
    }

    fn ticks(idle: u64, total: u64) -> Option<Ticks> {
        Some(Ticks { idle, total })
    }

    fn reading(cpu: Option<Ticks>, gpu: Option<Ticks>) -> Sample {
        Sample {
            cpu,
            mem: None,
            gpu: gpu.map(Gpu::Ticks),
        }
    }

    #[test]
    fn a_counter_running_backwards_keeps_the_previous_usage() {
        let mut meter = Meter::default();
        meter.record(reading(ticks(100, 200), ticks(0, 100)));
        meter.record(reading(ticks(150, 400), ticks(50, 200)));
        assert_eq!(meter.usage().cpu, Some(75.0));
        assert_eq!(meter.usage().gpu, Some(50.0));
        meter.record(reading(ticks(140, 500), ticks(10, 150)));
        assert_eq!(meter.usage().cpu, Some(75.0));
        assert_eq!(meter.usage().gpu, Some(50.0));
        assert!(!meter.is_priming());
        meter.record(reading(ticks(190, 600), ticks(60, 250)));
        assert_eq!(meter.usage().cpu, Some(50.0));
        assert_eq!(meter.usage().gpu, Some(50.0));
    }

    #[test]
    fn a_counter_running_backwards_before_any_usage_is_still_priming() {
        let mut meter = Meter::default();
        meter.record(reading(ticks(100, 200), None));
        meter.record(reading(ticks(90, 100), None));
        assert_eq!(meter.usage().cpu, None);
        assert!(meter.is_priming());
    }

    #[test]
    fn a_vanished_counter_drops_its_usage() {
        let mut meter = Meter::default();
        meter.record(reading(ticks(100, 200), ticks(0, 100)));
        meter.record(reading(ticks(150, 400), ticks(50, 200)));
        meter.record(reading(None, None));
        assert_eq!(meter.usage(), Usage::default());
    }
}
