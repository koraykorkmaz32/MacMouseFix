import SwiftUI

@main
struct MacMouseFixApp: App {
    @StateObject private var engine = MouseEngine()
    
    private var isTurkish: Bool {
        Locale.current.language.languageCode?.identifier == "tr"
    }
    
    var body: some Scene {
        MenuBarExtra("MouseFix", systemImage: "computermouse.fill") {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "computermouse.fill")
                        .foregroundColor(.accentColor)
                    Text(isTurkish ? "Harici Fare Kontrolü" : "External Mouse Control")
                        .font(.headline)
                    Spacer()
                    HStack(spacing: 4) {
                        Circle()
                            .fill(engine.hasAccessibilityPermission ? Color.green : Color.orange)
                            .frame(width: 8, height: 8)
                        Text(engine.hasAccessibilityPermission ? (isTurkish ? "Aktif" : "Active") : (isTurkish ? "İzin Bekliyor" : "Needs Permission"))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
                
                if !engine.hasAccessibilityPermission {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(isTurkish ? "Farenin algılanması için Erişilebilirlik izni gerekli." : "Accessibility permission is required to detect your mouse.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Button(isTurkish ? "Ayarları Aç ve İzin Ver" : "Grant Permission") {
                            engine.requestPermissions()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .padding(8)
                    .background(Color.orange.opacity(0.12))
                    .cornerRadius(6)
                }
                
                Divider()
                
                Group {
                    Toggle(isTurkish ? "Ters Kaydırma (Windows Yönü)" : "Reverse Scroll (Windows Direction)", isOn: $engine.isReverseScrollEnabled)
                    Toggle(isTurkish ? "Yumuşak Kaydırma (Smooth)" : "Smooth Scrolling", isOn: $engine.isSmoothScrollEnabled)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(isTurkish ? "Kaydırma Hızı" : "Scroll Speed")
                                .font(.subheadline)
                            Spacer()
                            Text(String(format: "%.1fx", engine.scrollSpeedMultiplier))
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Slider(value: $engine.scrollSpeedMultiplier, in: 0.5...4.0, step: 0.5)
                    }
                }
                
                Divider()
                
                Group {
                    Toggle(isTurkish ? "Yan Tuşlar (İleri / Geri)" : "Side Buttons (Back / Forward)", isOn: $engine.isSideButtonsEnabled)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text(isTurkish ? "Orta Tuş (Tekerlek Tıklaması)" : "Middle Button (Wheel Click)")
                            .font(.subheadline)
                        Picker("", selection: $engine.middleClickAction) {
                            ForEach(MiddleClickAction.allCases) { action in
                                Text(action.title(isTurkish: isTurkish)).tag(action)
                            }
                        }
                        .labelsHidden()
                    }
                }
                
                Divider()
                
                Toggle(isTurkish ? "Mac Açıldığında Başlat" : "Launch at Login", isOn: $engine.launchAtLogin)
                    .font(.subheadline)
                
                Text(isTurkish ? "Gizlilik: Hiçbir tuş veya veri kaydedilmez." : "Privacy: Zero data logging, works 100% offline.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                
                Divider()
                
                HStack {
                    Text("v1.0")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    
                    Spacer()
                    
                    Button(isTurkish ? "Çıkış" : "Quit") {
                        NSApplication.shared.terminate(nil)
                    }
                    .controlSize(.small)
                }
            }
            .padding(14)
            .frame(width: 285)
            .onAppear {
                engine.checkPermissions()
            }
        }
        .menuBarExtraStyle(.window)
    }
}
