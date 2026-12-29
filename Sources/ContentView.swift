import SwiftUI

// MARK: - Konfigurasi Data & URL GitHub
struct DataConfig {
    // Sesuaikan dengan URL raw GitHub dari proyek Android kamu (mbahgareng/dnp)
    static let githubRawBaseURL = "https://raw.githubusercontent.com/mbahgareng/dnp/main/"
    static let defaultFileName = "data.sdf" // Ganti sesuai nama file di repo dnp
    static let cacheKey = "cached_sdf_data"
}

// MARK: - Model Data Warna / Formula Tinting
struct ColorFormula: Identifiable, Codable {
    var id = UUID()
    var code: String
    var name: String
    var base: String
    var components: [ColorantItem]
    var basePrice: Double = 0
}

struct ColorantItem: Identifiable, Codable {
    var id = UUID()
    var colorantCode: String
    var amount: Double
    var pricePerUnit: Double
    
    var totalPrice: Double {
        return amount * pricePerUnit
    }
}

// MARK: - ViewModel (Logika Parsing, Kalkulasi & Offline Cache)
class TintingViewModel: ObservableObject {
    @Published var formulas: [ColorFormula] = []
    @Published var searchText: String = ""
    @Published var selectedSizeMultiplier: Double = 1.0 // 1.0 = 1L, 2.5 = 2.5L, dst.
    @Published var isLoading: Bool = false
    @Published var statusMessage: String = "Siap digunakan"
    @Published var isUsingCache: Bool = false
    
    let availableSizes: [(label: String, multiplier: Double)] = [
        ("1 Liter", 1.0),
        ("2.5 Liter", 2.5),
        ("5 Liter", 5.0),
        ("20 Liter (Pail)", 20.0)
    ]
    
    var filteredFormulas: [ColorFormula] {
        if searchText.trimmingCharacters(in: .whitespaces).isEmpty {
            return formulas
        }
        let query = searchText.lowercased()
        return formulas.filter {
            $0.code.lowercased().contains(query) ||
            $0.name.lowercased().contains(query) ||
            $0.base.lowercased().contains(query)
        }
    }
    
    init() {
        loadFromCache()
    }
    
    // Download file dari GitHub
    func fetchRemoteData() {
        guard let url = URL(string: DataConfig.githubRawBaseURL + DataConfig.defaultFileName) else {
            statusMessage = "URL GitHub tidak valid"
            return
        }
        
        isLoading = true
        statusMessage = "Mengunduh data dari GitHub..."
        
        URLSession.shared.dataTask(with: url) { [weak self] data, _, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isLoading = false
                
                if let error = error {
                    self.statusMessage = "Offline / Gagal download: \(error.localizedDescription)"
                    self.loadFromCache()
                    return
                }
                
                guard let data = data, let rawString = String(data: data, encoding: .utf8) else {
                    self.statusMessage = "Format data tidak terbaca"
                    return
                }
                
                // Simpan ke Offline Cache
                UserDefaults.standard.set(rawString, forKey: DataConfig.cacheKey)
                self.isUsingCache = false
                self.parseSDF(rawString)
                self.statusMessage = "Data berhasil diperbarui dari GitHub"
            }
        }.resume()
    }
    
    // Muat dari Offline Cache
    private func loadFromCache() {
        if let cached = UserDefaults.standard.string(forKey: DataConfig.cacheKey) {
            self.isUsingCache = true
            self.parseSDF(cached)
            self.statusMessage = "Menampilkan data offline (Cache)"
        }
    }
    
    // Parser dasar file .sdf / CSV (sesuaikan delimiter jika berbeda)
    private func parseSDF(_ content: String) {
        let lines = content.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        var parsed: [ColorFormula] = []
        
        for line in lines {
            // Skip baris header jika ada
            if line.lowercased().starts(with: "code") || line.lowercased().starts(with: "kode") {
                continue
            }
            
            let cols = line.components(separatedBy: ",")
            guard cols.count >= 3 else { continue }
            
            let code = cols[0].trimmingCharacters(in: .whitespacesAndNewlines)
            let name = cols[1].trimmingCharacters(in: .whitespacesAndNewlines)
            let base = cols[2].trimmingCharacters(in: .whitespacesAndNewlines)
            
            let basePrice = cols.count > 3 ? (Double(cols[3].trimmingCharacters(in: .whitespaces)) ?? 0) : 0
            
            parsed.append(ColorFormula(
                code: code,
                name: name,
                base: base,
                components: [],
                basePrice: basePrice
            ))
        }
        
        self.formulas = parsed
    }
}

// MARK: - Tampilan Utama SwiftUI (Dark Mode Support)
struct ContentView: View {
    @StateObject private var viewModel = TintingViewModel()
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Header Logo & Status
                VStack(spacing: 6) {
                    if let _ = UIImage(named: "logo_danapaint") {
                        Image("logo_danapaint")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 44)
                    } else {
                        Text("DANAPAINT TINTING")
                            .font(.title2.bold())
                            .foregroundColor(.accentColor)
                    }
                    
                    HStack(spacing: 6) {
                        Circle()
                            .fill(viewModel.isUsingCache ? Color.orange : Color.green)
                            .frame(width: 8, height: 8)
                        Text(viewModel.statusMessage)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 10)
                
                // Pemilih Ukuran Kemasan
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(viewModel.availableSizes, id: \.multiplier) { size in
                            Button(action: {
                                viewModel.selectedSizeMultiplier = size.multiplier
                            }) {
                                Text(size.label)
                                    .font(.subheadline.weight(.medium))
                                    .padding(.horizontal, 14)
