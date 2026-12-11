import Cocoa
import CoreGraphics
import ServiceManagement

enum MiddleClickAction: String, CaseIterable, Identifiable {
    case defaultBehavior = "default"
    case missionControl = "missionControl"
    case showDesktop = "showDesktop"
    
    var id: String { self.rawValue }
    
    func title(isTurkish: Bool) -> String {
        switch self {
        case .defaultBehavior:
            return isTurkish ? "Varsayılan (Orta Tık)" : "Default (Middle Click)"
        case .missionControl:
            return isTurkish ? "Mission Control (Pencereler)" : "Mission Control"
        case .showDesktop:
            return isTurkish ? "Masaüstünü Göster" : "Show Desktop"
        }
    }
}

final class MouseEngine: ObservableObject {
    private let defaults = UserDefaults.standard
    
    @Published var isReverseScrollEnabled: Bool {
        didSet { defaults.set(isReverseScrollEnabled, forKey: "isReverseScrollEnabled") }
    }
    @Published var isSmoothScrollEnabled: Bool {
        didSet { defaults.set(isSmoothScrollEnabled, forKey: "isSmoothScrollEnabled") }
    }
    @Published var scrollSpeedMultiplier: Double {
        didSet { defaults.set(scrollSpeedMultiplier, forKey: "scrollSpeedMultiplier") }
    }
    @Published var isSideButtonsEnabled: Bool {
        didSet { defaults.set(isSideButtonsEnabled, forKey: "isSideButtonsEnabled") }
    }
    @Published var middleClickAction: MiddleClickAction {
        didSet { defaults.set(middleClickAction.rawValue, forKey: "middleClickAction") }
    }
    @Published var launchAtLogin: Bool = false {
        didSet { updateLaunchAtLogin() }
    }
    @Published var hasAccessibilityPermission: Bool = false
    
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var permissionTimer: Timer?
    
    // Smooth Scroll Fizik Değişkenleri
    private var targetScrollDelta: Double = 0.0
    private var smoothTimer: DispatchSourceTimer?
    private let timerQueue = DispatchQueue(label: "com.adarsoft.smoothscroll", qos: .userInteractive)
    
    init() {
        // Kayıtlı ayarları yükle (ilk açılışta varsayılan değerleri ata)
        self.isReverseScrollEnabled = defaults.object(forKey: "isReverseScrollEnabled") as? Bool ?? true
        self.isSmoothScrollEnabled = defaults.object(forKey: "isSmoothScrollEnabled") as? Bool ?? true
        let savedSpeed = defaults.double(forKey: "scrollSpeedMultiplier")
        self.scrollSpeedMultiplier = savedSpeed > 0 ? savedSpeed : 1.5
        self.isSideButtonsEnabled = defaults.object(forKey: "isSideButtonsEnabled") as? Bool ?? true
        
        if let savedAction = defaults.string(forKey: "middleClickAction"),
           let action = MiddleClickAction(rawValue: savedAction) {
            self.middleClickAction = action
        } else {
            self.middleClickAction = .missionControl
        }
        
        checkPermissions()
        checkLaunchAtLoginStatus()
        
        if hasAccessibilityPermission {
            start()
        } else {
            startPermissionWatcher()
        }
    }
    
    func checkPermissions() {
        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false]
        let granted = AXIsProcessTrustedWithOptions(options)
        DispatchQueue.main.async {
            self.hasAccessibilityPermission = granted
            if granted && self.eventTap == nil {
                self.start()
                self.permissionTimer?.invalidate()
                self.permissionTimer = nil
            }
        }
    }
    
    func requestPermissions() {
        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        _ = AXIsProcessTrustedWithOptions(options)
        startPermissionWatcher()
    }
    
    private func startPermissionWatcher() {
        guard permissionTimer == nil else { return }
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.checkPermissions()
        }
    }
    
    private func checkLaunchAtLoginStatus() {
        if #available(macOS 13.0, *) {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
    }
    
    private func updateLaunchAtLogin() {
        if #available(macOS 13.0, *) {
            do {
                if launchAtLogin {
                    if SMAppService.mainApp.status != .enabled {
                        try SMAppService.mainApp.register()
                    }
                } else {
                    if SMAppService.mainApp.status == .enabled {
                        try SMAppService.mainApp.unregister()
                    }
                }
            } catch {
                // Sandbox kısıtlaması durumunda sessizce geç
            }
        }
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
        
        startSmoothScrollLoop()
    }
    
    private func startSmoothScrollLoop() {
        guard smoothTimer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: timerQueue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(8))
        timer.setEventHandler { [weak self] in
            self?.processSmoothScrollFrame()
        }
        timer.resume()
        smoothTimer = timer
    }
    
    private func processSmoothScrollFrame() {
        guard abs(targetScrollDelta) > 0.1 else {
            targetScrollDelta = 0
            return
        }
        
        let step = targetScrollDelta * 0.22
        targetScrollDelta -= step
        
        if let scrollEvent = CGEvent(
            scrollWheelEvent2Source: nil,
            units: .pixel,
            wheelCount: 1,
            wheel1: Int32(step),
            wheel2: 0,
            wheel3: 0
        ) {
            scrollEvent.setIntegerValueField(.eventSourceUserData, value: 999)
            scrollEvent.post(tap: .cghidEventTap)
        }
    }
    
    private func handleEvent(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if event.getIntegerValueField(.eventSourceUserData) == 999 {
            return Unmanaged.passUnretained(event)
        }
        
        // Sistem tap'i zaman aşımına uğratırsa otomatik yeniden etkinleştir
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }
        
        // 1. Kaydırma Tekerleği Kontrolü (Sadece Harici Fare)
        if type == .scrollWheel {
            let isContinuous = event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0
            
            if !isContinuous {
                var deltaY = Double(event.getIntegerValueField(.scrollWheelEventDeltaAxis1))
                
                if isReverseScrollEnabled {
                    deltaY = -deltaY
                }
                
                if isSmoothScrollEnabled {
                    targetScrollDelta += deltaY * 18.0 * scrollSpeedMultiplier
                    return nil
                } else {
                    let scaledDelta = Int64(deltaY * scrollSpeedMultiplier)
                    event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: scaledDelta)
                    event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: Double(scaledDelta) * 10.0)
                }
            }
        }
        
        // 2. Fare Tuşları (2: Orta Tuş, 3: Yan Geri, 4: Yan İleri)
        if type == .otherMouseDown {
            let buttonNumber = event.getIntegerValueField(.mouseEventButtonNumber)
            
            if buttonNumber == 2 && middleClickAction != .defaultBehavior {
                switch middleClickAction {
                case .missionControl:
                    triggerSystemShortcut(keyCode: 126, flags: .maskControl)
                case .showDesktop:
                    triggerSystemShortcut(keyCode: 103, flags: [])
                case .defaultBehavior:
                    break
                }
                return nil
            }
            
            if isSideButtonsEnabled {
                if buttonNumber == 3 {
                    triggerSystemShortcut(keyCode: 33, flags: .maskCommand)
                    return nil
                } else if buttonNumber == 4 {
                    triggerSystemShortcut(keyCode: 30, flags: .maskCommand)
                    return nil
                }
            }
        }
        
        return Unmanaged.passUnretained(event)
    }
    
    private func triggerSystemShortcut(keyCode: CGKeyCode, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .hidSystemState)
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        
        if !flags.isEmpty {
            keyDown?.flags = flags
            keyUp?.flags = flags
        }
        
        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)
    }
}
