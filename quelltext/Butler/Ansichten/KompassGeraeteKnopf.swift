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
    @State private var vorschlag = ""
    @State private var einrichten = false
    @State private var zeigen = false
    private var ziel: URL? { KompassVerweis.pruefen(adresse) }

    var body: some View {
        HStack(spacing: 8) {
            Button {
                if ziel == nil { vorschlag = ""; einrichten = true }
                else { zeigen = true }
            } label: {
                Label(ziel == nil ? "Gemeinsamen Eingang verbinden" : "Auf allen Geräten öffnen",
                      systemImage: "laptopcomputer.and.iphone")
                    .font(KP.dm(16, fett: true)).multilineTextAlignment(.leading)
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                    .background(KP.wald, in: RoundedRectangle(cornerRadius: 16))
                    .foregroundStyle(KP.creme)
            }.buttonStyle(.plain)
            if ziel != nil {
                Button { vorschlag = adresse; einrichten = true } label: {
                    Image(systemName: "gearshape").frame(width: 44, height: 44)
                }.accessibilityLabel("Kompass-Adresse ändern")
            }
        }
        .sheet(isPresented: $einrichten) {
            NavigationStack {
                Form {
                    Section {
                        TextField("Dein privater Kompass-Link", text: $vorschlag)
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        if let ort = KompassVerweis.pruefen(vorschlag) {
                            Text(ort.absoluteString).font(.footnote).foregroundStyle(.secondary)
                        } else if !vorschlag.isEmpty {
                            Text("Nutze deinen HTTPS-Link auf chatgpt.site ohne weitere Zusätze.").font(.footnote)
                        }
                    } header: { Text("Adresse für dieses Gerät") }
                    footer: {
                        Text("Füge einmal deinen eigenen Kompass-Link ein. Im privaten Webeingang meldest du dich mit demselben Konto wie am Computer an. Lokale Aufgaben, Kalender und Erinnerungen bleiben davon getrennt.")
                    }
                    if !adresse.isEmpty {
                        Button("Link auf diesem Gerät entfernen", role: .destructive) {
                            adresse = ""; einrichten = false
                        }
                    }
                }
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
