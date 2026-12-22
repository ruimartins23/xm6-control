import CoreServices
import Darwin
import Foundation
import OSLog

/// WidgetKit can keep the previous extension alive across a Finder or ditto
/// replacement. Its archives then fail validation against the new bundle.
enum WidgetUpdate {
    private static let logger = Logger(subsystem: "com.local.xm6control", category: "WidgetUpdate")
    private static let registrationKey = "registeredWidgetInstallation"

    /// Run off the main thread. Return true if an installation change was detected.
    static func refreshIfNeeded(in app: Bundle = .main, defaults: UserDefaults = .standard) -> Bool {
        guard let plugins = app.builtInPlugInsURL,
              let widget = Bundle(url: plugins.appendingPathComponent("XM6Widget.appex")),
              widget.bundleIdentifier == "com.local.xm6control.widget",
              let build = widget.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
              build == app.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
              let binary = widget.executableURL?.resolvingSymlinksInPath() else { return false }

        var file = stat()
        guard stat(binary.path, &file) == 0 else { return false }
        let installation = "\(binary.path):\(build):\(file.st_dev):\(file.st_ino)"
        guard defaults.string(forKey: registrationKey) != installation else { return false }

        let status = LSRegisterURL(app.bundleURL as CFURL, true)
        guard status == noErr else {
            logger.error("Launch Services registration failed (\(status))")
            return true
        }
        let registration = Process()
        registration.executableURL = URL(fileURLWithPath: "/usr/bin/pluginkit")
        registration.arguments = ["-a", widget.bundleURL.path]
        do {
            try registration.run()
            let deadline = ContinuousClock.now + .seconds(5)
            while registration.isRunning && ContinuousClock.now < deadline {
                Thread.sleep(forTimeInterval: 0.05)
            }
            if registration.isRunning {
                registration.terminate()
                logger.error("Widget registration timed out")
                return true
            }
            guard registration.terminationStatus == 0 else {
                logger.error("Widget registration failed (\(registration.terminationStatus))")
                return true
            }
        } catch {
            logger.error("Could not register the widget: \(error.localizedDescription)")
            return true
        }

        if retireOldWidget(at: binary.path, installed: file) {
            defaults.set(installation, forKey: registrationKey)
            logger.notice("Registered XM6 widget build \(build, privacy: .public)")
        }
        return true
    }

    /// Only consider this user's extension at this exact path. A different
    /// installation can have the same bundle ID, executable name and build.
    static func retireOldWidget(at path: String, installed: stat) -> Bool {
        let path = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        let type = UInt32(PROC_UID_ONLY)
        let size = proc_listpids(type, getuid(), nil, 0)
        guard size > 0 else { return false }
        var pids = [pid_t](repeating: 0, count: Int(size) / MemoryLayout<pid_t>.stride + 32)
        let bytes = pids.withUnsafeMutableBytes {
            proc_listpids(type, getuid(), $0.baseAddress, Int32($0.count))
        }
        guard bytes > 0, Int(bytes) < pids.count * MemoryLayout<pid_t>.stride else { return false }

        var success = true
        var name = [CChar](repeating: 0, count: 64)
        for pid in pids.prefix(Int(bytes) / MemoryLayout<pid_t>.stride) where pid > 0 {
            guard proc_name(pid, &name, UInt32(name.count)) > 0, String(cString: name) == "XM6Widget",
                  executablePath(pid) == path else { continue }
            // The path stays the same after an update. Compare the mapped executable
            // with the file on disk, never the modification date or process age.
            var region = proc_regionwithpathinfo()
            let length = Int32(MemoryLayout.size(ofValue: region))
            guard proc_pidinfo(pid, PROC_PIDREGIONPATHINFO, 0, &region, length) == length,
                  region.prp_prinfo.pri_protection & UInt32(VM_PROT_EXECUTE) != 0 else {
                success = false
                continue
            }
            let mapped = region.prp_vip.vip_vi.vi_stat
            guard mapped.vst_dev == installed.st_dev, mapped.vst_ino != 0 else {
                success = false
                continue
            }
            if mapped.vst_ino == installed.st_ino { continue }
            // Bail out if another install raced the registration.
            var current = stat()
            guard stat(path, &current) == 0, current.st_dev == installed.st_dev,
                  current.st_ino == installed.st_ino else { return false }
            guard executablePath(pid) == path else { continue }
            guard kill(pid, SIGTERM) == 0 else {
                if errno != ESRCH { success = false }
                continue
            }
            logger.notice("Retired stale XM6 widget process \(pid)")
            let deadline = ContinuousClock.now + .seconds(2)
            while executablePath(pid) == path {
                if ContinuousClock.now >= deadline { return false }
                Thread.sleep(forTimeInterval: 0.05)
            }
        }
        if !success { logger.error("Widget update incomplete. Will retry on next launch.") }
        return success
    }

    private static func executablePath(_ pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return URL(fileURLWithPath: String(cString: buffer)).resolvingSymlinksInPath().path
    }
}
