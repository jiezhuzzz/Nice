/// ssh(1)'s getopt string: each of these letters consumes the rest of its
/// cluster, or the next argument when it ends the cluster.
const TAKES_VALUE: &str = "BbcDEeFIiJLlmOoPpQRSWw";

/// Kept as typed, so a `~/.ssh/config` alias stays an alias.
pub fn destination(command: &[String]) -> Option<&str> {
    let (program, args) = command.split_first()?;
    if program.rsplit('/').next() != Some("ssh") {
        return None;
    }
    let mut args = args.iter();
    while let Some(arg) = args.next() {
        if arg == "--" {
            return args.next().map(|arg| host(arg));
        }
        match arg.strip_prefix('-').filter(|flags| !flags.is_empty()) {
            Some(flags) => {
                if flags.find(|flag| TAKES_VALUE.contains(flag)) == Some(flags.len() - 1) {
                    args.next();
                }
            }
            None => return Some(host(arg)),
        }
    }
    None
}

fn host(destination: &str) -> &str {
    let (authority, uri) = match destination.strip_prefix("ssh://") {
        Some(authority) => (authority, true),
        None => (destination, false),
    };
    let host = authority
        .rsplit_once('@')
        .map_or(authority, |(_, host)| host);
    match (uri, host.strip_prefix('[')) {
        (false, _) => host,
        (true, Some(literal)) => literal
            .split_once(']')
            .map_or(literal, |(address, _)| address),
        (true, None) => host.split_once(':').map_or(host, |(name, _)| name),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn destination_of(command: &[&str]) -> Option<String> {
        let command: Vec<String> = command.iter().map(|arg| (*arg).to_owned()).collect();
        destination(&command).map(str::to_owned)
    }

    #[test]
    fn the_first_operand_is_the_destination() {
        assert_eq!(
            destination_of(&["ssh", "nixmini"]).as_deref(),
            Some("nixmini")
        );
        assert_eq!(
            destination_of(&["ssh", "nixmini", "uptime"]).as_deref(),
            Some("nixmini")
        );
        assert_eq!(
            destination_of(&["/usr/bin/ssh", "-t", "jie@nixmini"]).as_deref(),
            Some("nixmini")
        );
        assert_eq!(
            destination_of(&["ssh", "--", "nixmini"]).as_deref(),
            Some("nixmini")
        );
    }

    #[test]
    fn option_values_are_not_destinations() {
        assert_eq!(
            destination_of(&["ssh", "-p", "22", "nixmini"]).as_deref(),
            Some("nixmini")
        );
        assert_eq!(
            destination_of(&["ssh", "-vp", "22", "nixmini"]).as_deref(),
            Some("nixmini")
        );
        assert_eq!(
            destination_of(&["ssh", "-p22", "nixmini"]).as_deref(),
            Some("nixmini")
        );
        assert_eq!(
            destination_of(&["ssh", "-pv", "nixmini"]).as_deref(),
            Some("nixmini")
        );
        assert_eq!(
            destination_of(&["ssh", "-o", "User=jie", "-J", "jump", "nixmini"]).as_deref(),
            Some("nixmini")
        );
    }

    #[test]
    fn uris_lose_their_user_and_port() {
        assert_eq!(
            destination_of(&["ssh", "ssh://jie@nixmini:2222"]).as_deref(),
            Some("nixmini")
        );
        assert_eq!(
            destination_of(&["ssh", "ssh://jie@[::1]:2222"]).as_deref(),
            Some("::1")
        );
        assert_eq!(
            destination_of(&["ssh", "ssh://[fe80::1]"]).as_deref(),
            Some("fe80::1")
        );
    }

    #[test]
    fn other_commands_and_bare_ssh_have_no_destination() {
        assert_eq!(destination_of(&["mosh", "nixmini"]), None);
        assert_eq!(destination_of(&["ssh", "-p", "22"]), None);
        assert_eq!(destination_of(&[]), None);
    }
}
