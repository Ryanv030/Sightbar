import SwiftUI

@MainActor final class TokenWidget: ObservableObject, IntegratedWidget {
    let id = Integration.tokens.rawValue
    let gate = IntegrationGate()
    func clearReadings() {
        totals = nil
        failed = false
    }
    let title = "Token Meter"
    @Published private(set) var totals: TokenTotals?
    @Published private(set) var failed = false
    @Published private(set) var busy = false
    var stale:Bool { failed || (totals?.saved.timeIntervalSinceNow ?? 0) < -180 }
    func refresh() {
        guard let grant = gate.grant else { return }
        guard !busy else { return }
        busy = true
        let previous = totals
        Task {
            let result = await Task.detached(priority:.utility) { try? TokenTotals.load(previous:previous) }.value
            busy = false
            guard grant == gate.grant else { return }
            failed = result == nil
            if let result { totals = result }
        }
    }
    func badge() -> AnyView { AnyView(TokensBadge(source:self)) }
    func panel(close:@escaping () -> Void) -> AnyView { AnyView(TokensPanel(source:self,close:close)) }
}

private struct TokensBadge: View {
    @ObservedObject var source:TokenWidget
    var body: some View {
        HStack(spacing:6) {
            Image(systemName:"chart.bar.fill").foregroundStyle(source.stale ? Color.orange : Color.lime)
            Text(source.totals.map {TokenTotals.compact($0.today.total)} ?? "—")
                .font(.system(size:13,weight:.bold,design:.rounded)).monospacedDigit()
            Text("TOK").font(.system(size:10,weight:.bold)).foregroundStyle(Color.dim)
        }
    }
}

private struct TokensPanel: View {
    @ObservedObject var source:TokenWidget
    let close: () -> Void
    @State private var section = 0
    @State private var failedOpen = false
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            WidgetTitle(title:"Token Meter",symbol:"chart.bar.fill",close:close)
            HStack(spacing:2) {
                ForEach(0..<3,id:\.self) { index in
                    Button { section = index } label: {
                        Text(["Today","7 days","Limits"][index]).fontWeight(.semibold)
                            .frame(maxWidth:.infinity).frame(height:27)
                            .background(section == index ? Color.lime : Color.clear,in:Capsule())
                            .foregroundStyle(section == index ? Color.ink : Color.dim)
                            .contentShape(Capsule())
                    }
                }
            }.padding(3).background(.black.opacity(0.22),in:Capsule())
            VStack(alignment:.leading,spacing:10) {
                if let totals = source.totals {
                    if section == 2 { limits(totals.limits) }
                    else { breakdown(section == 0 ? totals.today : totals.week) }
                } else {
                    Text(source.failed ? "No readable cache. Open Token Meter and let it finish a scan." : "Reading Token Meter…").foregroundStyle(Color.dim)
                }
            }.frame(maxWidth:.infinity,minHeight:187,maxHeight:187,alignment:.topLeading)
            Divider()
            HStack {
                Button {
                    source.refresh()
                } label: {
                    HStack(spacing:5) {
                        Image(systemName:"arrow.clockwise")
                        if let date = source.totals?.saved {
                            Text((source.stale ? "Stale · " : "Saved ") + date.formatted(date:.omitted,time:.shortened))
                        } else { Text("Retry") }
                    }.font(.caption).foregroundStyle(source.stale ? Color.orange : Color.dim)
                }.disabled(source.busy).help("Reload local cache")
                Spacer()
                Button(failedOpen ? "App unavailable" : "Open Token Meter ↗") {
                    WidgetLink.open(source.id) { ok in failedOpen = !ok; if ok { close() } }
                }.foregroundStyle(Color.violet)
            }
        }.widgetCard()
    }

    @ViewBuilder private func breakdown(_ bucket:TokenTotals.Bucket) -> some View {
        let ids = Set(["anthropic","openai","antigravity","grok"]).union(bucket.providers.keys)
        let rows = ids.sorted { a,b in
            let x = bucket.providers[a,default:0], y = bucket.providers[b,default:0]
            return x == y ? a < b : x > y
        }
        Text(bucket.total.formatted()).font(.system(size:26,weight:.bold,design:.rounded)).monospacedDigit()
        Text("Tokens including \(TokenTotals.compact(bucket.cached)) cache reads").foregroundStyle(Color.dim)
        VStack(spacing:10) {
            ForEach(rows.prefix(4),id:\.self) { id in
                let amount = bucket.providers[id,default:0]
                HStack {
                    Text(TokenTotals.name(id)).frame(width:78,alignment:.leading)
                    bar(Double(amount)/Double(max(1,bucket.total)),color:id == "openai" ? .lime : .violet)
                    Text(TokenTotals.compact(amount)).monospacedDigit().frame(width:63,alignment:.trailing)
                }.help("\(amount.formatted()) tokens")
            }
        }.padding(.vertical,5)
        Text("Grok counts CLI usage only. Bot chats are excluded.").font(.caption).foregroundStyle(Color.dim)
    }

    @ViewBuilder private func limits(_ rows:[TokenTotals.Limit]) -> some View {
        Text("Active limits · last recorded usage").foregroundStyle(Color.dim)
        if rows.isEmpty { Text("No current limit readings.") }
        ScrollView {
            VStack(spacing:12) {
                ForEach(rows,id:\.title) { row in
                    VStack(spacing:5) {
                        HStack {
                            Text(row.title)
                            Spacer()
                            Text("Resets "+Date(timeIntervalSince1970:row.end/1000).formatted(.dateTime.month().day().hour().minute()))
                                .font(.caption).foregroundStyle(Color.dim)
                            Text("\(Int(row.pct.rounded()))%").monospacedDigit()
                        }
                        bar(row.pct/100,color:row.pct >= 80 ? .orange : .lime)
                    }.help("Recorded "+Date(timeIntervalSince1970:row.at/1000).formatted())
                }
            }
        }
    }

    private func bar(_ value:Double,color:Color) -> some View {
        GeometryReader { proxy in
            Capsule().fill(.white.opacity(0.1)).overlay(alignment:.leading) {
                Capsule().fill(color).frame(width:proxy.size.width*min(1,max(0,value)))
            }
        }.frame(height:6)
    }
}
