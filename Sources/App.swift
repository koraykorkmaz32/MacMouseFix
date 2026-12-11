import SwiftUI

@main
struct MacMouseFixApp: App {
    @StateObject private var engine = MouseEngine()
    
    var body: some Scene {
        MenuBarExtra("MouseFix", systemImage: "computermouse.fill") {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "computermouse.fill")
                        .foregroundColor(.accentColor)
                    Text("Harici Fare Kontrolü")
                        .font(.headline)
                    Spacer()
                    Circle()
                        .fill(engine.hasAccessibilityPermission ? Color.green : Color.orange)
                        .frame(width: 8, height: 8)
                }
                
                if !engine.hasAccessibilityPermission {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Farenin algılanması için Erişilebilirlik izni gerekli.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Button("İzin Ver ve Başlat") {
                            engine.requestPermissions()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .padding(8)
                    .background(Color.orange.opacity(0.1))
                    .cornerRadius(6)
                }
                
                Divider()
                
                Group {
                    Toggle("Ters Kaydırma (Windows Yönü)", isOn: $engine.isReverseScrollEnabled)
                    Toggle("Yumuşak Kaydırma (Smooth Scroll)", isOn: $engine.isSmoothScrollEnabled)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Kaydırma Hızı")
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
                    Toggle("Yan Tuşlar (İleri / Geri)", isOn: $engine.isSideButtonsEnabled)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Orta Tuş (Tekerlek Tıklaması)")
                            .font(.subheadline)
                        Picker("", selection: $engine.middleClickAction) {
                            ForEach(MiddleClickAction.allCases) { action in
                                Text(action.rawValue).tag(action)
                            }
                        }
                        .labelsHidden()
                    }
                }
                
                Divider()
                
                Toggle("Mac Açıldığında Başlat", isOn: $engine.launchAtLogin)
                    .font(.subheadline)
                
                Text("Gizlilik: Hiçbir veri kaydedilmez veya dışarı aktarılmaz.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                
                Divider()
                
                HStack {
                    Button("İzni Kontrol Et") {
                        engine.checkPermissions()
                        if engine.hasAccessibilityPermission {
                            engine.start()
                        }
                    }
                    .controlSize(.small)
                    
                    Spacer()
                    
                    Button("Çıkış") {
                        NSApplication.shared.terminate(nil)
                    }
                    .controlSize(.small)
                }
            }
            .padding(14)
            .frame(width: 280)
            .onAppear {
                engine.checkPermissions()
                if engine.hasAccessibilityPermission {
                    engine.start()
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}
