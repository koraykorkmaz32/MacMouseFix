import SwiftUI

@main
struct MacMouseFixApp: App {
    @StateObject private var engine = MouseEngine()
    
    var body: some Scene {
        MenuBarExtra("MouseFix", systemImage: "computermouse.fill") {
            VStack(alignment: .leading, spacing: 12) {
                Text("Harici Fare Ayarları")
                    .font(.headline)
                
                if !engine.hasAccessibilityPermission {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Erişilebilirlik izni gerekli")
                            .font(.caption)
                            .foregroundColor(.orange)
                        
                        Button("İzin Ver ve Başlat") {
                            engine.requestPermissions()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    Divider()
                }
                
                Toggle("Ters Kaydırma (Windows Yönü)", isOn: $engine.isReverseScrollEnabled)
                Toggle("Yan Tuşlar (İleri / Geri)", isOn: $engine.isSideButtonsEnabled)
                
                Divider()
                
                HStack {
                    Button("Durumu Yenile") {
                        engine.checkPermissions()
                        if engine.hasAccessibilityPermission {
                            engine.start()
                        }
                    }
                    Spacer()
                    Button("Çıkış") {
                        NSApplication.shared.terminate(nil)
                    }
                }
            }
            .padding()
            .frame(width: 260)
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