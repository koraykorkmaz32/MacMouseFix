import Cocoa
import CoreGraphics
import ServiceManagement

enum MiddleClickAction: String, CaseIterable, Identifiable {
    case defaultBehavior = "Varsayılan (Orta Tık)"
    case missionControl = "Mission Control (Pencereler)"
    case showDesktop = "Masaüstünü Göster"
    
    var id: String { self.rawValue }
}

final class MouseEngine: ObservableObject {
    @Published var isReverseScrollEnabled: Bool = true
    @Published var isSmoothScrollEnabled: Bool = true
    @Published var scrollSpeedMultiplier: Double = 1.5
    @Published var isSideButtonsEnabled: Bool = true
    @Published var middleClickAction: MiddleClickAction = .missionControl
    @Published var launchAtLogin: Bool = false {
        didSet { updateLaunchAtLogin() }
    }
    @Published var hasAccessibilityPermission: Bool = false
    
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    
    // Smooth Scroll Fizik Değişkenleri
    private var targetScrollDelta: Double = 0.0
    private var smoothTimer: DispatchSourceTimer?
    private let timerQueue = DispatchQueue(label: "com.adarsoft.smoothscroll", qos: .userInteractive)
    
    init() {
        checkPermissions()
        checkLaunchAtLoginStatus()
    }
    
    func checkPermissions() {
        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false]
        hasAccessibilityPermission = AXIsProcessTrustedWithOptions(options)
    }
    
    func requestPermissions() {
        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        hasAccessibilityPermission = AXIsProcessTrustedWithOptions(options)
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
                print("Başlangıç ayarı güncellenemedi: \(error)")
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
        let timer = DispatchSource.makeTimerSource(queue: timerQueue)
        // ~120Hz (8ms aralıklarla) akıcı interpolasyon döngüsü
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
        
        // Kalan mesafenin %22'sini bu karede kaydır (yumuşak sönümleme eğrisi)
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
            // Kendi ürettiğimiz olayı tekrar yakalamamak için özel imza (999) ekliyoruz
            scrollEvent.setIntegerValueField(.eventSourceUserData, value: 999)
            scrollEvent.post(tap: .cghidEventTap)
        }
    }
    
    private func handleEvent(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // Kendi ürettiğimiz yumuşak kaydırma sinyallerini doğrudan geçir
        if event.getIntegerValueField(.eventSourceUserData) == 999 {
            return Unmanaged.passUnretained(event)
        }
        
        // 1. Kaydırma Tekerleği Kontrolü
        if type == .scrollWheel {
            // Trackpad sinyalleri sürekli (continuous) faz bilgisi taşır; harici fareler taşımaz
            let isContinuous = event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0
            
            if !isContinuous {
                var deltaY = Double(event.getIntegerValueField(.scrollWheelEventDeltaAxis1))
                
                if isReverseScrollEnabled {
                    deltaY = -deltaY
                }
                
                if isSmoothScrollEnabled {
                    // Tekerlek darbesini piksel hedef havuzuna ekle ve ham olayı yut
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
            
            // Orta Tuş (Tekerlek Tıklaması)
            if buttonNumber == 2 && middleClickAction != .defaultBehavior {
                switch middleClickAction {
                case .missionControl:
                    triggerSystemShortcut(keyCode: 126, flags: .maskControl) // Ctrl + Yukarı Ok
                case .showDesktop:
                    triggerSystemShortcut(keyCode: 103, flags: []) // F11
                case .defaultBehavior:
                    break
                }
                return nil
            }
            
            // Yan Tuşlar
            if isSideButtonsEnabled {
                if buttonNumber == 3 {
                    triggerSystemShortcut(keyCode: 33, flags: .maskCommand) // Cmd + [ (Geri)
                    return nil
                } else if buttonNumber == 4 {
                    triggerSystemShortcut(keyCode: 30, flags: .maskCommand) // Cmd + ] (İleri)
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
