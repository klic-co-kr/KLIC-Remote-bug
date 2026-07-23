import Foundation
import Darwin

final class SingleInstance {
    private var fd: Int32 = -1

    func acquire() -> Bool {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Remote-bug", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let path = dir.appendingPathComponent("single.lock").path
        fd = open(path, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else { return true } // fail-open
        return flock(fd, LOCK_EX | LOCK_NB) == 0
    }
}
