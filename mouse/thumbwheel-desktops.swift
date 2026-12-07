import AppKit
import ApplicationServices

var tap: CFMachPort!
let callback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        CGEvent.tapEnable(tap: tap, enable: true)
        return Unmanaged.passUnretained(event)
    }
    let button = event.getIntegerValueField(.mouseEventButtonNumber)
    guard button == 3 || button == 4 else {
        return Unmanaged.passUnretained(event)
    }
    if type == .otherMouseDown {
        let arrow: CGKeyCode = button == 3 ? 123 : 124
        NSLog("Thumb buttons: switching %@", arrow == 123 ? "left" : "right")
        DispatchQueue.main.async {
            let source = CGEventSource(stateID: .hidSystemState)!
            for (key, down, flags): (CGKeyCode, Bool, CGEventFlags) in [
                (59, true, .maskControl), (arrow, true, [.maskControl, .maskSecondaryFn]),
                (arrow, false, [.maskControl, .maskSecondaryFn]), (59, false, [])
            ] {
                let keyEvent = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)!
                if key == 59 { keyEvent.type = .flagsChanged }
                keyEvent.timestamp = DispatchTime.now().uptimeNanoseconds
                keyEvent.setIntegerValueField(.keyboardEventKeyboardType, value: Int64(source.keyboardType))
                keyEvent.flags = flags
                keyEvent.post(tap: .cgSessionEventTap)
            }
        }
    }
    return nil
}
guard AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) else {
    fputs("Grant this utility Accessibility access in System Settings, then relaunch.\n", stderr)
    exit(1)
}
tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                       options: .defaultTap, eventsOfInterest: (1 << CGEventType.otherMouseDown.rawValue)
                           | (1 << CGEventType.otherMouseUp.rawValue) | (1 << CGEventType.otherMouseDragged.rawValue),
                       callback: callback, userInfo: nil)
guard let tap else { fputs("Could not intercept mouse button events.\n", stderr); exit(1) }
let runLoopSource = CFMachPortCreateRunLoopSource(nil, tap, 0)!
CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
CGEvent.tapEnable(tap: tap, enable: true)
print("Side buttons switch desktops. Press Control-C to stop.")
NSLog("Thumb buttons: ready, event tap enabled")
CFRunLoopRun()
