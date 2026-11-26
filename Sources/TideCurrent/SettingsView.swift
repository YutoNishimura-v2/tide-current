import SwiftUI

enum LegalLinks {
    private static let base = URL(string: "https://yutonishimura-v2.github.io/tide-current/legal/")!
    static let privacy = base.appendingPathComponent("privacy.html")
    static let terms = base.appendingPathComponent("terms.html")
    static let appleEULA = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
}

struct SettingsView: View {
    var body: some View {
        List {
            Section("データの出典") {
                Text("このアプリは、海上保安庁の海洋状況表示システム（海しる）APIで取得した情報をもとに作成しています。")
                Text("サービスの内容は、海上保安庁が保証したものではありません。")
                Text("航海には使用しないでください。航海には書誌第781号「潮汐表」を使用してください。")
            }
            Section("規約とプライバシー") {
                Link("利用規約", destination: LegalLinks.terms)
                Link("プライバシーポリシー", destination: LegalLinks.privacy)
            }
        }
        .navigationTitle("設定")
    }
}
