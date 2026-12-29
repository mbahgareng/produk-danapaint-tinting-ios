import SwiftUI
import Foundation

// MARK: - Model Data (Setara data class Android)
struct FormulaPair: Identifiable, Hashable {
    let id = UUID()
    let kodePasta: String
    let nilaiDasar: Double
}

struct ProdukTinting: Identifiable, Hashable {
    let id = UUID()
    let colourName: String
    let colourCode: String
    let collection: String
    let product: String
    let base: String
    let rawA: String
    let rawB: String
    let rawF: String
    let ukuranDasar: Double
    let formulaPairs: [FormulaPair]
}

struct BarisHarga: Hashable {
    let kolA: String
    let kolB: String
    let kolC: String
    let rawD: String
    let hargaD: Double
}

// MARK: - ViewModel (Logika Parsing, Auto-Update GitHub & Kalkulasi)
final class TintingViewModel: ObservableObject {
    @Published var daftarProduk: [ProdukTinting] = []
    @Published var daftarAcuanHarga: [BarisHarga] = []
    @Published var mapHargaTintaPer1000Ml: [String: Double] = [:]

    @Published var colourNameQuery: String = ""
    @Published var colourCodeQuery: String = ""
    @Published var showNameSuggestions: Bool = false
    @Published var showCodeSuggestions: Bool = false
    @Published var dariKlikDropdown: Bool = false

    @Published var daftarUkuran: [String] = []
    @Published var ukuranTerpilih: String = ""

    @Published var statusTeks: String = ""
    @Published var isDownloading: Bool = false

    private let baseRawUrl = "https://raw.githubusercontent.com/mbahgareng/dnp/main/"
    private let updateInfoUrl = "https://raw.githubusercontent.com/mbahgareng/dnp/main/update"
    private let localFileName = "cache_tinting.sdf"
    private let keyLastVersion = "last_version"

    private var localFileURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent(localFileName)
    }

    init() {
        if FileManager.default.fileExists(atPath: localFileURL.path),
           let content = try? String(contentsOf: localFileURL, encoding: .utf8) {
            parseSdf(content)
            statusTeks = ""
        } else {
            statusTeks = "Menyiapkan data..."
        }
        cekDanUpdateData()
    }

    var nameSuggestions: [String] {
        let q = colourNameQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let unik = Array(Set(daftarProduk.map { $0.colourName }.filter { !$0.isEmpty })).sorted()
        guard !q.isEmpty else { return Array(unik.prefix(25)) }
        return Array(unik.filter { $0.lowercased().contains(q) }.prefix(30))
    }

    var codeSuggestions: [String] {
        let q = colourCodeQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let unik = Array(Set(daftarProduk.map { $0.colourCode }.filter { !$0.isEmpty })).sorted()
        guard !q.isEmpty else { return Array(unik.prefix(25)) }
        return Array(unik.filter { $0.lowercased().contains(q) }.prefix(30))
    }

    var produkCocokTeks: [ProdukTinting] {
        let qName = colourNameQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let qCode = colourCodeQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return daftarProduk.filter { item in
            (qName.isEmpty || item.colourName.lowercased().contains(qName)) &&
            (qCode.isEmpty || item.colourCode.lowercased().contains(qCode))
        }
    }

    var ketikanSudahTuntas: Bool {
        let qName = colourNameQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let qCode = colourCodeQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cocokPersisNama = !qName.isEmpty && produkCocokTeks.contains { $0.colourName.lowercased() == qName }
        let cocokPersisKode = !qCode.isEmpty && produkCocokTeks.contains { $0.colourCode.lowercased() == qCode }
        return dariKlikDropdown || cocokPersisNama || cocokPersisKode
    }

    func perbaruiSpinnerUkuran() {
        let cocok = produkCocokTeks
        guard ketikanSudahTuntas && !cocok.isEmpty else {
            daftarUkuran = []
            ukuranTerpilih = ""
            return
        }

        var hasilUnik: [String] = []
        for baris in daftarAcuanHarga {
            let match = cocok.contains { item in
                let bLow = item.rawB.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let fLow = item.rawF.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let aLow = item.rawA.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                return (baris.kolA == bLow && baris.kolB == fLow && !bLow.isEmpty && !fLow.isEmpty) ||
                       (baris.kolA == fLow && baris.kolB == bLow && !bLow.isEmpty && !fLow.isEmpty) ||
                       (baris.kolA == aLow && baris.kolB == bLow && !aLow.isEmpty && !bLow.isEmpty)
            }
            if match {
                let cTrim = baris.kolC.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cTrim.isEmpty && !hasilUnik.contains(cTrim) {
                    hasilUnik.append(cTrim)
                }
            }
        }

        daftarUkuran = hasilUnik
        if hasilUnik.isEmpty {
            ukuranTerpilih = ""
        } else if !hasilUnik.contains(ukuranTerpilih) {
            ukuranTerpilih = hasilUnik[0]
        }
    }

    func ambilAngkaUkuran(_ teksUkuran: String) -> Double {
        let trimmed = teksUkuran.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "Tidak tersedia" { return 0.0 }
        let pattern = #"\d+(?:[.,]\d+)?"#
        if let range = trimmed.range(of: pattern, options: .regularExpression) {
            let angka = trimmed[range].replacingOccurrences(of: ",", with: ".")
            return Double(angka) ?? 0.0
        }
        return 0.0
    }

    func bersihkanAngkaHarga(_ teks: String) -> Double {
        let hanyaAngka = teks.replacingOccurrences(of: "[^0-9]", with: "", options: .regularExpression)
        return Double(hanyaAngka) ?? 0.0
    }

    func cariHargaBerdasarkanBFC(rawBProduk: String, rawFProduk: String, rawAProduk: String, ukuranC: String) -> Double {
        let bLow = rawBProduk.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let fLow = rawFProduk.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let aLow = rawAProduk.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cLow = ukuranC.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if !cLow.isEmpty && cLow != "tidak tersedia" {
            if let cocok = daftarAcuanHarga.first(where: { $0.kolA == bLow && $0.kolB == fLow && $0.kolC.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == cLow }) {
                return cocok.hargaD
            }
            if let cocok = daftarAcuanHarga.first(where: { $0.kolA == fLow && $0.kolB == bLow && $0.kolC.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == cLow }) {
                return cocok.hargaD
            }
            if let cocok = daftarAcuanHarga.first(where: { $0.kolA == aLow && $0.kolB == bLow && $0.kolC.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == cLow }) {
                return cocok.hargaD
            }
        }

        if let cocok = daftarAcuanHarga.first(where: { $0.kolA == bLow && $0.kolB == fLow && !bLow.isEmpty && !fLow.isEmpty }) {
            return cocok.hargaD
        }
        if let cocok = daftarAcuanHarga.first(where: { $0.kolA == fLow && $0.kolB == bLow && !bLow.isEmpty && !fLow.isEmpty }) {
            return cocok.hargaD
        }
        return 0.0
    }

    func hitungRasio(untuk item: ProdukTinting) -> Double {
        let nilaiUkuranDipilih = ambilAngkaUkuran(ukuranTerpilih)
        if nilaiUkuranDipilih > 0.0 && item.ukuranDasar > 0.0 {
            return nilaiUkuranDipilih / item.ukuranDasar
        }
        return 1.0
    }

    func hitungHargaTotal(untuk item: ProdukTinting) -> (hargaBase: Double, hargaTotal: Double) {
        let rasio = hitungRasio(untuk: item)
        var totalHargaTinta = 0.0
        for pair in item.formulaPairs {
            let jumlahMl = pair.nilaiDasar * rasio
            let hargaPer1000 = mapHargaTintaPer1000Ml[pair.kodePasta.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] ?? 0.0
            totalHargaTinta += (jumlahMl / 1000.0) * hargaPer1000
        }
        let hargaBase = cariHargaBerdasarkanBFC(
            rawBProduk: item.rawB,
            rawFProduk: item.rawF,
            rawAProduk: item.rawA,
            ukuranC: ukuranTerpilih
        )
        return (hargaBase, hargaBase + totalHargaTinta)
    }

    func formatRupiah(_ amount: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: "id_ID")
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: amount)) ?? "Rp 0"
    }

    func cekDanUpdateData(force: Bool = false) {
        guard let urlUpdate = URL(string: updateInfoUrl) else { return }
        DispatchQueue.main.async { self.isDownloading = true }

        URLSession.shared.dataTask(with: urlUpdate) { [weak self] data, _, error in
            guard let self = self else { return }
            if error != nil || data == nil {
                DispatchQueue.main.async {
                    self.isDownloading = false
                    if self.daftarProduk.isEmpty {
                        self.statusTeks = "Gagal memuat data"
                    }
                }
                return
            }

            let rawUpdate = String(data: data!, encoding: .utf8) ?? ""
            let namaFileTerbaru = rawUpdate
                .components(separatedBy: .newlines)
                .first?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            guard !namaFileTerbaru.isEmpty else {
                DispatchQueue.main.async { self.isDownloading = false }
                return
            }

            let versiTersimpan = UserDefaults.standard.string(forKey: self.keyLastVersion) ?? ""
            if !force && namaFileTerbaru == versiTersimpan && FileManager.default.fileExists(atPath: self.localFileURL.path) {
                DispatchQueue.main.async { self.isDownloading = false }
                return
            }

            let namaEncoded = namaFileTerbaru.replacingOccurrences(of: " ", with: "%20")
            let urlFinalString = namaFileTerbaru.hasPrefix("http") ? namaFileTerbaru : "\(self.baseRawUrl)\(namaEncoded)"
            guard let urlCsv = URL(string: urlFinalString) else {
                DispatchQueue.main.async { self.isDownloading = false }
                return
            }

            URLSession.shared.dataTask(with: urlCsv) { csvData, _, csvError in
                DispatchQueue.main.async {
                    self.isDownloading = false
                    if let csvData = csvData, csvError == nil,
                       let csvString = String(data: csvData, encoding: .utf8), !csvString.isEmpty {
                        try? csvString.write(to: self.localFileURL, atomically: true, encoding: .utf8)
                        UserDefaults.standard.set(namaFileTerbaru, forKey: self.keyLastVersion)
                        self.parseSdf(csvString)
                        self.perbaruiSpinnerUkuran()
                        self.statusTeks = "Data diperbarui (\(namaFileTerbaru))"
                    } else if self.daftarProduk.isEmpty {
                        self.statusTeks = "Gagal memuat data"
                    }
                }
            }.resume()
        }.resume()
    }

    private func parseSdf(_ content: String) {
        var hasil: [ProdukTinting] = []
        var mapBase: [String: String] = [:]
        var listBase: [String] = []
        var mapCollection: [String: String] = [:]
        var tempAcuanHarga: [BarisHarga] = []
        var tempHargaTinta: [String: Double] = [:]

        var sedangDiBlokProductTable = false
        var sedangDiBlokCanTable = false
        var sedangDiBlokFormulaTable = false

        let lines = content.components(separatedBy: .newlines)

        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)

            if trimmed.range(of: "##4 - Product Table", options: .caseInsensitive) != nil {
                sedangDiBlokProductTable = true; continue
            }
            if trimmed.range(of: "##4 - END TABLE", options: .caseInsensitive) != nil {
                sedangDiBlokProductTable = false; continue
            }
            if trimmed.range(of: "##2 - Prefilled Can Table", options: .caseInsensitive) != nil {
                sedangDiBlokCanTable = true; continue
            }
            if trimmed.range(of: "##2 - END TABLE", options: .caseInsensitive) != nil {
                sedangDiBlokCanTable = false; continue
            }
            if trimmed.range(of: "##1 - Formula Table", options: .caseInsensitive) != nil {
                sedangDiBlokFormulaTable = true; continue
            }
            if trimmed.range(of: "##1 - END TABLE", options: .caseInsensitive) != nil {
                sedangDiBlokFormulaTable = false; continue
            }

            if trimmed.isEmpty || trimmed.hasPrefix("##") { continue }

            let kolom = rawLine.components(separatedBy: ",")
            func col(_ idx: Int) -> String {
                guard idx >= 0 && idx < kolom.count else { return "" }
                var s = kolom[idx].trimmingCharacters(in: .whitespacesAndNewlines)
                if s.hasPrefix("\"") && s.hasSuffix("\"") && s.count >= 2 {
                    s.removeFirst(); s.removeLast()
                }
                return s
            }

            if sedangDiBlokProductTable {
                if let idxLabel = kolom.firstIndex(where: {
                    var s = $0.trimmingCharacters(in: .whitespacesAndNewlines)
                    if s.hasPrefix("\"") && s.hasSuffix("\"") && s.count >= 2 { s.removeFirst(); s.removeLast() }
                    return s.caseInsensitiveCompare("Product Name") == .orderedSame
                }) {
                    for cIdx in (idxLabel + 1)..<kolom.count {
                        let rawCell = col(cIdx)
                        if rawCell.contains("=") {
                            let parts = rawCell.split(separator: "=", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                            if parts.count == 2 {
                                let kunci = parts[0]
                                let nilaiPenuh = parts[1]
                                let nilaiPendek = nilaiPenuh.contains("-") ? String(nilaiPenuh.split(separator: "-").last ?? "").trimmingCharacters(in: .whitespacesAndNewlines) : nilaiPenuh
                                if !kunci.isEmpty && !nilaiPendek.isEmpty {
                                    mapBase[kunci.lowercased()] = nilaiPendek
                                    mapBase[nilaiPenuh.lowercased()] = nilaiPendek
                                    mapBase[nilaiPendek.lowercased()] = nilaiPendek
                                    if !listBase.contains(nilaiPendek) { listBase.append(nilaiPendek) }
                                }
                            }
                        } else if !rawCell.isEmpty {
                            let nilaiPendek = rawCell.contains("-") ? String(rawCell.split(separator: "-").last ?? "").trimmingCharacters(in: .whitespacesAndNewlines) : rawCell
                            mapBase[rawCell.lowercased()] = nilaiPendek
                            if !listBase.contains(nilaiPendek) { listBase.append(nilaiPendek) }
                        }
                    }
                    continue
                }
                let keyColl = col(0)
                let valColl = col(1)
                if !keyColl.isEmpty && !valColl.isEmpty && !keyColl.contains("=") {
                    mapCollection[keyColl.lowercased()] = valColl
                }
                continue
            }

            if sedangDiBlokCanTable {
                let valA = col(0).lowercased()
                let valB = col(1).lowercased()
                let valC = col(2)
                let rawHargaD = col(3)
                let nilaiHarga = bersihkanAngkaHarga(rawHargaD)
                if nilaiHarga > 0 && !valC.isEmpty && (!valA.isEmpty || !valB.isEmpty) {
                    tempAcuanHarga.append(BarisHarga(kolA: valA, kolB: valB, kolC: valC, rawD: rawHargaD, hargaD: nilaiHarga))
                }
                continue
            }

            if sedangDiBlokFormulaTable {
                let rawA = col(0)
                let rawB = col(1)
                let cName = col(2)
                let rawD = col(3)
                let cCode = col(20)
                let cColl = mapCollection[rawB.lowercased()] ?? rawB
                let ukuranDasarD = Double(rawD.replacingOccurrences(of: ",", with: ".")) ?? 1.0

                let rawBaseF = col(5)
                let cBase: String
                if rawBaseF.isEmpty {
                    cBase = ""
                } else if let mapped = mapBase[rawBaseF.lowercased()] {
                    cBase = mapped
                } else if rawBaseF.contains("=") {
                    let afterEq = String(rawBaseF.split(separator: "=", maxSplits: 1).last ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    cBase = afterEq.contains("-") ? String(afterEq.split(separator: "-").last ?? "").trimmingCharacters(in: .whitespacesAndNewlines) : afterEq
                } else if rawBaseF.contains("-") {
                    cBase = String(rawBaseF.split(separator: "-").last ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                } else {
                    cBase = listBase.first(where: { rawBaseF.range(of: $0, options: .caseInsensitive) != nil }) ?? rawBaseF
                }

                var pairs: [FormulaPair] = []
                for cIdx in stride(from: 6, through: 16, by: 2) {
                    let kodePasta = col(cIdx)
                    let nilaiTeks = col(cIdx + 1)
                    if !kodePasta.isEmpty, let nilaiAngka = Double(nilaiTeks.replacingOccurrences(of: ",", with: ".")) {
                        pairs.append(FormulaPair(kodePasta: kodePasta, nilaiDasar: nilaiAngka))
                    }
                }

                if !cName.isEmpty || !cCode.isEmpty {
                    hasil.append(ProdukTinting(
                        colourName: cName,
                        colourCode: cCode,
                        collection: cColl,
                        product: rawD,
                        base: cBase,
                        rawA: rawA,
                        rawB: rawB,
                        rawF: rawBaseF,
                        ukuranDasar: ukuranDasarD,
                        formulaPairs: pairs
                    ))
                }
                continue
            }

            let kodeTinta = col(0)
            let rawHargaTinta = col(4)
            let hargaPer1000 = Double(rawHargaTinta.replacingOccurrences(of: ",", with: ".")) ?? bersihkanAngkaHarga(rawHargaTinta)
            let kind = col(6)
            let regexCocok = kodeTinta.range(of: "^[A-Za-z0-9_-]{2,8}$", options: .regularExpression) != nil
            if !kodeTinta.isEmpty &&
                kodeTinta.caseInsensitiveCompare("Colourant Code") != .orderedSame &&
                !kodeTinta.lowercased().hasPrefix("colourant") &&
                hargaPer1000 > 0 &&
                (kind.caseInsensitiveCompare("DISPENSED") == .orderedSame || regexCocok) {
                tempHargaTinta[kodeTinta.lowercased()] = hargaPer1000
            }
        }

        self.daftarProduk = hasil
        self.daftarAcuanHarga = tempAcuanHarga
        self.mapHargaTintaPer1000Ml = tempHargaTinta
    }
}

// MARK: - Tampilan Utama (Konversi persis dari activity_main.xml)
struct ContentView: View {
    @StateObject private var vm = TintingViewModel()
    @Environment(\.colorScheme) private var colorScheme

    private var bgUtama: Color {
        colorScheme == .dark ? Color(.systemBackground) : Color(red: 245/255, green: 245/255, blue: 245/255) // #F5F5F5
    }
    private var bgKotak: Color {
        colorScheme == .dark ? Color(.secondarySystemBackground) : .white
    }
    private var borderKotak: Color {
        colorScheme == .dark ? Color(white: 0.35) : Color(white: 0.72)
    }
    private var warnaTeksUtama: Color {
        colorScheme == .dark ? .white : .black
    }
    private var warnaJumlahHasil: Color {
        colorScheme == .dark ? Color(white: 0.8) : Color(red: 51/255, green: 51/255, blue: 51/255) // #333333
    }
    private var warnaPemisah: Color {
        colorScheme == .dark ? Color(red: 85/255, green: 85/255, blue: 85/255) : Color(red: 187/255, green: 187/255, blue: 187/255)
    }
    private var warnaLabelUkuran: Color {
        colorScheme == .dark ? Color(red: 204/255, green: 204/255, blue: 204/255) : Color(red: 68/255, green: 68/255, blue: 68/255)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header: Logo (40x40) + Judul "Produk Danapaint Tinting"
            HStack(alignment: .center, spacing: 12) {
                if UIImage(named: "logo_danapaint") != nil {
                    Image("logo_danapaint")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 40, height: 40)
                }
                Text("Produk Danapaint Tinting")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(warnaTeksUtama)
                Spacer()
            }
            .padding(.bottom, 16)

            // Wadah GroupBox Search (FrameLayout dengan label "Search" di garis atas)
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 6) {
                    // Baris 1: Colour Name
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .center, spacing: 0) {
                            Text("Colour Name")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(warnaTeksUtama)
                                .frame(width: 110, alignment: .leading)

                            TextField("", text: $vm.colourNameQuery)
                                .font(.system(size: 13))
                                .foregroundColor(warnaTeksUtama)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                                .padding(.horizontal, 6)
                                .frame(height: 28)
                                .background(bgKotak)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 3)
                                        .stroke(borderKotak, lineWidth: 1)
                                )
                                .onChange(of: vm.colourNameQuery) { newVal in
                                    vm.dariKlikDropdown = false
                                    vm.showNameSuggestions = !newVal.isEmpty
                                    vm.perbaruiSpinnerUkuran()
                                }
                        }

                        if vm.showNameSuggestions && !vm.nameSuggestions.isEmpty && !vm.ketikanSudahTuntas {
                            dropdownSaran(items: vm.nameSuggestions) { dipilih in
                                vm.colourNameQuery = dipilih
                                vm.showNameSuggestions = false
                                vm.dariKlikDropdown = true
                                vm.perbaruiSpinnerUkuran()
                            }
                            .padding(.leading, 110)
                        }
                    }

                    // Baris 2: Colour Code
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .center, spacing: 0) {
                            Text("Colour Code")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(warnaTeksUtama)
                                .frame(width: 110, alignment: .leading)

                            TextField("", text: $vm.colourCodeQuery)
                                .font(.system(size: 13))
                                .foregroundColor(warnaTeksUtama)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                                .padding(.horizontal, 6)
                                .frame(height: 28)
                                .background(bgKotak)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 3)
                                        .stroke(borderKotak, lineWidth: 1)
                                )
                                .onChange(of: vm.colourCodeQuery) { newVal in
                                    vm.dariKlikDropdown = false
                                    vm.showCodeSuggestions = !newVal.isEmpty
                                    vm.perbaruiSpinnerUkuran()
                                }
                        }

                        if vm.showCodeSuggestions && !vm.codeSuggestions.isEmpty && !vm.ketikanSudahTuntas {
                            dropdownSaran(items: vm.codeSuggestions) { dipilih in
                                vm.colourCodeQuery = dipilih
                                vm.showCodeSuggestions = false
                                vm.dariKlikDropdown = true
                                vm.perbaruiSpinnerUkuran()
                            }
                            .padding(.leading, 110)
                        }
                    }

                    // Baris 3: Pilihan Ukuran (L/KG) — disembunyikan dulu di awal
                    if vm.ketikanSudahTuntas && !vm.daftarUkuran.isEmpty {
                        HStack(alignment: .center, spacing: 0) {
                            Text("Ukuran (L/KG)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(warnaTeksUtama)
                                .frame(width: 110, alignment: .leading)

                            Menu {
                                ForEach(vm.daftarUkuran, id: \.self) { ukuran in
                                    Button(ukuran) {
                                        vm.ukuranTerpilih = ukuran
                                    }
                                }
                            } label: {
                                HStack {
                                    Text(vm.ukuranTerpilih.isEmpty ? "Pilih ukuran" : vm.ukuranTerpilih)
                                        .font(.system(size: 13))
                                        .foregroundColor(warnaTeksUtama)
                                    Spacer()
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 11))
                                        .foregroundColor(.secondary)
                                }
                                .padding(.horizontal, 6)
                                .frame(height: 28)
                                .background(bgKotak)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 3)
                                        .stroke(borderKotak, lineWidth: 1)
                                )
                            }
                        }
                    }
                }
                .padding(.leading, 16)
                .padding(.top, 18)
                .padding(.trailing, 16)
                .padding(.bottom, 12)
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(borderKotak, lineWidth: 1)
                )
                .padding(.top, 8)

                // Label "Search" di garis atas
                Text("Search")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(warnaTeksUtama)
                    .padding(.horizontal, 4)
                    .background(bgUtama)
                    .padding(.leading, 12)
            }

            // Jumlah Hasil
            Text(teksJumlahHasil)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(warnaJumlahHasil)
                .padding(.top, 12)
                .padding(.bottom, 4)

            // Area Hasil Pencarian (ScrollView monospace dalam kotak berbingkai)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    isiHasilView
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(bgKotak)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(borderKotak, lineWidth: 1)
            )
        }
        .padding(16)
        .background(bgUtama.ignoresSafeArea())
    }

    private var teksJumlahHasil: String {
        let qName = vm.colourNameQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let qCode = vm.colourCodeQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !vm.statusTeks.isEmpty && (qName.isEmpty && qCode.isEmpty) {
            return vm.statusTeks
        }
        if qName.isEmpty && qCode.isEmpty {
            return ""
        }
        if !vm.ketikanSudahTuntas {
            return "Ditemukan \(vm.produkCocokTeks.count) saran..."
        }
        return "Hasil: \(vm.produkCocokTeks.count) data"
    }

    @ViewBuilder
    private func dropdownSaran(items: [String], onSelect: @escaping (String) -> Void) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(items, id: \.self) { saran in
                    Button {
                        onSelect(saran)
                    } label: {
                        Text(saran)
                            .font(.system(size: 13))
                            .foregroundColor(warnaTeksUtama)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 7)
                    }
                    Divider()
                }
            }
        }
        .frame(maxHeight: 150)
        .background(bgKotak)
        .overlay(
            RoundedRectangle(cornerRadius: 3)
                .stroke(borderKotak, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var isiHasilView: some View {
        let qName = vm.colourNameQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let qCode = vm.colourCodeQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let cocok = vm.produkCocokTeks

        if qName.isEmpty && qCode.isEmpty {
            Text(vm.daftarProduk.isEmpty ? "Mengunduh database pertama kali..." : "Silakan pilih atau ketik lengkap Colour Name / Colour Code.")
                .font(.system(size: 12.5, design: .monospaced))
                .foregroundColor(warnaTeksUtama)
                .lineSpacing(4)
        } else if !vm.ketikanSudahTuntas {
            Text("")
                .font(.system(size: 12.5, design: .monospaced))
        } else if cocok.isEmpty {
            Text("Data tidak ditemukan.")
                .font(.system(size: 12.5, design: .monospaced))
                .foregroundColor(warnaTeksUtama)
        } else {
            ForEach(Array(cocok.prefix(50).enumerated()), id: \.element.id) { index, item in
                let rasio = vm.hitungRasio(untuk: item)
                let harga = vm.hitungHargaTotal(untuk: item)

                if index > 0 {
                    Text("────────────────────────────────")
                        .font(.system(size: 12.5, design: .monospaced))
                        .foregroundColor(warnaPemisah)
                        .padding(.vertical, 8)
                }

                VStack(alignment: .leading, spacing: 4) {
                    monoRow("Colour Name :", item.colourName)
                    monoRow("Colour Code :", item.colourCode)
                    monoRow("Collection  :", item.collection)
                    monoRow("Base        :", item.base)

                    if !item.formulaPairs.isEmpty {
                        Text("Formula")
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundColor(warnaTeksUtama)
                            .padding(.top, 8)

                        ForEach(item.formulaPairs) { pair in
                            let hasilML = pair.nilaiDasar * rasio
                            HStack(spacing: 0) {
                                Text("\(pair.kodePasta.padding(toLength: 4, withPad: " ", startingAt: 0)) : ")
                                    .font(.system(size: 12.5, design: .monospaced))
                                    .foregroundColor(warnaTeksUtama)
                                Text(String(format: "%.2f ML", hasilML))
                                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(warnaTeksUtama)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Harga:")
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundColor(warnaTeksUtama)
                        if harga.hargaBase > 0 {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(vm.formatRupiah(harga.hargaTotal))
                                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                                    .foregroundColor(warnaTeksUtama)
                                if !vm.ukuranTerpilih.isEmpty && vm.ukuranTerpilih != "Tidak tersedia" {
                                    Text("(\(vm.ukuranTerpilih))")
                                        .font(.system(size: 12.5, design: .monospaced))
                                        .foregroundColor(warnaLabelUkuran)
                                }
                            }
                        } else {
                            Text("Harga tidak ditemukan")
                                .font(.system(size: 12.5, design: .monospaced))
                                .italic()
                                .foregroundColor(warnaTeksUtama)
                        }
                    }
                    .padding(.top, 8)
                }
            }

            if cocok.count > 50 {
                Text("\n(...dan \(cocok.count - 50) data lainnya, persempit pencarian)")
                    .font(.system(size: 12, design: .monospaced))
                    .italic()
                    .foregroundColor(warnaTeksUtama)
            }
        }
    }

    private func monoRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 4) {
            Text(label)
                .font(.system(size: 12.5, design: .monospaced))
                .foregroundColor(warnaTeksUtama)
            Text(value)
                .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                .foregroundColor(warnaTeksUtama)
        }
    }
}
