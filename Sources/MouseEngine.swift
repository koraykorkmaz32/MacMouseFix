import Cocoa
import CoreGraphics

final class MouseEngine: ObservableObject {
    @Published var isReverseScrollEnabled: Bool = true
    @Published var isSideButtonsEnabled: Bool = true
    @Published var hasAccessibilityPermission: Bool = false
    
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    
    init() {
        checkPermissions()
    }
    
    func checkPermissions() {
        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false]
        hasAccessibilityPermission = AXIsProcessTrustedWithOptions(options)
    }
    
    func requestPermissions() {
        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        hasAccessibilityPermission = AXIsProcessTrustedWithOptions(options)
    }
    
    func start() {
        guard eventTap == nil else { return }
        
        let eventMask = (1 << CGEventType.scrollWheel.rawValue) |
                        (1 << CGEventType.otherMouseDown.rawValue)
        
        let selfPointer = Unmanaged.passUnretained(self).toOpaque()
        
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(eventMask),
            callback: { (proxy, type, event, refcon) -> Unmanaged<CGEvent>? in
                guard let refcon = refcon else { return Unmanaged.passUnretained(event) }
                let engine = Unmanaged<MouseEngine>.fromOpaque(refcon).takeUnretainedValue()
                return engine.handleEvent(proxy: proxy, type: type, event: event)
            },
            userInfo: selfPointer
        ) else {
            return
        }
        
        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }
    
    private func handleEvent(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // 1. Kaydırma Tekerleği Kontrolü
        if type == .scrollWheel && isReverseScrollEnabled {
            // Trackpad sinyalleri sürekli (continuous) faz bilgisi taşır; harici fareler taşımaz.
            let isContinuous = event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0
            
            if !isContinuous {
                let deltaY = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
                let pointDeltaY = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)
                let fixedPtDeltaY = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
                
                event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: -deltaY)
                event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: -pointDeltaY)
                event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: -fixedPtDeltaY)
            }
        }
        
        // 2. Yan Tuşlar (3: Geri, 4: İleri)
        if type == .otherMouseDown && isSideButtonsEnabled {
            let buttonNumber = event.getIntegerValueField(.mouseEventButtonNumber)
            
            if buttonNumber == 3 {
                sendNavigationShortcut(keyCode: 33) // Cmd + [ (Geri)
                return nil
            } else if buttonNumber == 4 {
                sendNavigationShortcut(keyCode: 30) // Cmd + ] (İleri)
                return nil
            }
        }
        
        return Unmanaged.passUnretained(event)
    }
    
    private func sendNavigationShortcut(keyCode: CGKeyCode) {
        let source = CGEventSource(stateID: .hidSystemState)
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        
        keyDown?.flags = .maskCommand
        keyUp?.flags = .maskCommand
        
        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)
    }
}