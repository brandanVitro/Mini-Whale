import Foundation

// The entire authorized command is fixed here. Its only arguments are an OS
// process ID and a fresh UUID. Never run a script or helper from a writable
// app bundle as root. The only user-writable input is the existence of a lease.
struct PowerSession {
    let identifier = UUID().uuidString
    let owner = getpid()
    var lease: String { "/private/tmp/MiniWhale-" + identifier }
    var ready: String { "/private/var/run/MiniWhale-" + identifier }

    static let functions = #"""
    export LC_ALL=C
    umask 077
    power_state() {
        output=$(/usr/bin/pmset -g) || return 1
        printf '%s\n' "$output" | /usr/bin/awk '
            /^System-wide power settings/ {valid=1}
            $1=="SleepDisabled" {found=1; state=$2}
            END {if (!valid || (found && state !~ /^[01]$/)) exit 1; print found ? state : 0}'
    }
    battery() {
        output=$(/usr/bin/pmset -g batt) || return 1
        printf '%s\n' "$output" | /usr/bin/awk '
            /InternalBattery/ && match($0, /[0-9]+%/) {
                level=substr($0, RSTART, RLENGTH-1)+0
                if (level<=100) {print level; valid=1; exit}
            }
            END {if (!valid) exit 1}'
    }
    restore() {
        for attempt in 1 2 3; do
            if /usr/bin/pmset -a disablesleep 0 >/dev/null && [ "$(power_state)" = 0 ]; then return 0; fi
            /bin/sleep 1
        done
        return 1
    }
    """#

    var guardScript: String {
        Self.functions + "\n" + #"""
        owner=\#(owner)
        lease=\#(lease)
        ready=\#(ready)
        reserve=\#(Battery.reserve)
        live() { [ -d "$lease" ] && kill -0 "$owner" 2>/dev/null; }
        owns=0
        cleanup() {
            trap '' HUP INT TERM
            if [ "$owns" = 1 ]; then
                if ! restore; then echo restoreFailed; return 1; fi
                owns=0
            fi
            if [ -d "$ready" ]; then /bin/rmdir "$ready"; fi
            return 0
        }
        live || { echo stopped; exit 0; }
        case "$(power_state)" in
            0) ;;
            1) echo conflict; exit 0 ;;
            *) echo unreadable; exit 0 ;;
        esac
        level=$(battery) || { echo unknown; exit 0; }
        [ "$level" -gt "$reserve" ] || { echo low; exit 0; }
        trap 'cleanup' EXIT
        trap 'exit 1' HUP INT TERM
        owns=1
        /usr/bin/pmset -a disablesleep 1 >/dev/null || { echo denied; exit 0; }
        [ "$(power_state)" = 1 ] || { echo denied; exit 0; }
        /bin/mkdir "$ready" || { echo denied; exit 0; }

        # Native power notifications drop the lease immediately. Independently
        # verify the reserve and setting even if the UI thread stops responding.
        reason=stopped
        while live; do
            level=$(battery) || { reason=unknown; break; }
            if [ "$level" -le "$reserve" ]; then reason=reserve; break; fi
            [ "$(power_state)" = 1 ] || { reason=changed; break; }
            count=0
            while [ "$count" -lt 15 ] && live; do
                /bin/sleep 2
                count=$((count+1))
            done
        done
        if [ "$reason" = stopped ]; then
            level=$(battery) || level=101
            if [ "$level" -le "$reserve" ]; then reason=reserve; fi
        fi
        cleanup || { trap - EXIT; exit 0; }
        trap - EXIT
        if [ "$reason" = reserve ]; then
            /usr/bin/pmset sleepnow >/dev/null || { echo sleepFailed; exit 0; }
        fi
        echo "$reason"
        """#
    }

    static let repairScript = functions + "\n" + "if restore; then echo restored; else echo restoreFailed; fi"

    func appleScript(repair: Bool) -> String {
        let script = repair ? Self.repairScript : guardScript
        let prompt = repair ? "Mini Whale needs permission to restore normal system sleep." :
            "Mini Whale will keep this Mac awake with the lid closed and request sleep at 15% battery. Keep it ventilated."
        let shell = "/usr/bin/lockf -t 0 /private/var/run/local.MiniWhale.lock /bin/sh -c '" +
            script.replacingOccurrences(of: "'", with: "'\\''") + "'"
        let escaped = shell.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return """
        with timeout of 31536000 seconds
            do shell script "\(escaped)" with administrator privileges with prompt "\(prompt)"
        end timeout
        """
    }
}
