import SwiftUI
import SafariServices

/// Nur die vom Anwender gewählte private Kompass-Adresse wird lokal behalten.
/// Die Webanmeldung bleibt in SafariServices. Keine App-Daten im Link.
enum KompassVerweis {
    static func pruefen(_ eingabe: String) -> URL? {
        let text = eingabe.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.utf8.count <= 255,
              let teile = URLComponents(string: text), teile.scheme?.lowercased() == "https",
              teile.user == nil, teile.password == nil, teile.port == nil,
              teile.query == nil, teile.fragment == nil,
              ["", "/", "/eingang", "/eingang/"].contains(teile.percentEncodedPath),
              let host = teile.percentEncodedHost?.lowercased(),
              host.hasSuffix(".chatgpt.site"), !host.contains(".."),
              host.split(separator: ".").count >= 3, host.first != ".",
              host.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 46 })
        else { return nil }
        return URL(string: "https://" + host + "/eingang")
    }
}

private struct KompassWebansicht: UIViewControllerRepresentable {
    let ort: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: ort)
    }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

struct KompassGeraeteKnopf: View {
    @AppStorage("Nova.KompassWeb.eigeneSeite") private var adresse = ""
    @Environment(\.colorScheme) private var schema
    @State private var vorschlag = ""
    @State private var einrichten = false
    @State private var zeigen = false
    private var farbe: EingangTinte { EingangTinte(schema: schema) }
    private var ziel: URL? { KompassVerweis.pruefen(adresse) }
    private var titel: String {
        ziel == nil ? "Gemeinsamen Eingang verbinden" : "Gemeinsamen Eingang im Web öffnen"
    }

    var body: some View {
        HStack(spacing: 8) {
            Button {
                if ziel == nil {
                    vorschlag = ""
                    einrichten = true
                } else {
                    zeigen = true
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "laptopcomputer.and.iphone")
                    Text(titel)
                        .font(KP.dm(15, fett: true)).multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: ziel == nil ? "chevron.right" : "arrow.up.right")
                        .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 6).frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(titel)
            .accessibilityHint("Separater Webeingang ohne automatischen Abgleich mit dieser Liste.")
            if ziel != nil {
                Button { vorschlag = adresse; einrichten = true } label: {
                    Image(systemName: "gearshape").frame(width: 44, height: 44)
                }.accessibilityLabel("Kompass-Adresse ändern")
            }
        }
        .buttonStyle(.plain).foregroundStyle(farbe.leise)
        .sheet(isPresented: $einrichten) {
            NavigationStack {
                Form {
                    Section {
                        Label("Webeingang für mehrere Geräte", systemImage: "laptopcomputer.and.iphone")
                            .font(KP.dm(16, fett: true))
                        Text("Öffne deinen privaten Webeingang mit demselben Konto wie am Computer. Lokale Aufgaben, Kalender und Erinnerungen bleiben getrennt. Es gibt keinen automatischen Abgleich.")
                            .font(KP.dm(15)).foregroundStyle(farbe.leise)
                    }
                    .listRowBackground(farbe.flaeche)
                    Section {
                        TextField("Dein privater Kompass-Link", text: $vorschlag)
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        if let ort = KompassVerweis.pruefen(vorschlag) {
                            Text(verbatim: ort.absoluteString).font(KP.dm(14)).foregroundStyle(farbe.leise)
                        } else if !vorschlag.isEmpty {
                            Text("Nutze deinen HTTPS-Link auf chatgpt.site ohne weitere Zusätze.")
                                .font(KP.dm(14)).foregroundStyle(farbe.akzent)
                        }
                    } header: { Text("Adresse für dieses Gerät") }
                    footer: {
                        Text("Füge deinen eigenen Kompass-Link ein. Nova merkt sich die Adresse nur auf diesem Gerät.")
                    }
                    .listRowBackground(farbe.flaeche)
                    if !adresse.isEmpty {
                        Button("Link auf diesem Gerät entfernen", role: .destructive) {
                            adresse = ""
                            einrichten = false
                        }
                        .listRowBackground(farbe.flaeche)
                    }
                }
                .scrollContentBackground(.hidden).background(farbe.grund)
                .font(KP.dm()).tint(farbe.tinte)
                .navigationTitle("Gemeinsamer Eingang").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Abbrechen") { einrichten = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Speichern") {
                            guard let ort = KompassVerweis.pruefen(vorschlag) else { return }
                            adresse = ort.absoluteString
                            einrichten = false
                        }.disabled(KompassVerweis.pruefen(vorschlag) == nil)
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $zeigen) {
            if let ort = ziel { KompassWebansicht(ort: ort).ignoresSafeArea() }
        }
    }
}
