import SwiftUI

struct WiFiGuideRow {
    let label:String
    let range:ClosedRange<Int>
    let unit:String

    var bounds:String {
        func number(_ n:Int) -> String { String(n).replacingOccurrences(of:"-",with:"−") }
        let lo = range.lowerBound, hi = range.upperBound
        if lo == Int.min { return "\(number(hi)) \(unit) or lower" }
        if hi == Int.max { return "\(number(lo)) \(unit) or higher" }
        return "\(number(lo)) to \(number(hi)) \(unit)"
    }
}

// A reading owns its explanation even when mixed into a custom design.
// Use only the value approved for this row. No additional samples or requests.
extension Recipe.Reading {
    var wifiGuide:[WiFiGuideRow] {
        switch self {
        case .wifiSignal:
            return WiFiStrength.allCases.map { WiFiGuideRow(label:$0.rawValue,range:$0.range,unit:"dBm") }
        case .wifiNoise:
            return [
                .init(label:"Quiet",range:Int.min ... -90,unit:"dBm"),
                .init(label:"Moderate",range:-89 ... -81,unit:"dBm"),
                .init(label:"Noisy",range:-80 ... Int.max,unit:"dBm")
            ]
        case .wifiSNR:
            return [
                .init(label:"Good for calls",range:25 ... Int.max,unit:"dB"),
                .init(label:"OK for browsing",range:20 ... 24,unit:"dB"),
                .init(label:"May cut out",range:Int.min ... 19,unit:"dB")
            ]
        default: return []
        }
    }

    func tooltip(for value:ReadingValue) -> String? {
        guard let text = explanation(value:value.text) else { return nil }
        guard let number = value.wifiNumber else { return text }
        let lines = wifiGuide.map { row in
            (row.range.contains(number) ? "✓ " : "") + row.label + " · " + row.bounds
        }
        return ([text] + lines).joined(separator:"\n")
    }

    func explanation(value:String) -> String? {
        if isWiFi {
            switch value {
            case "Off": return "Wi-Fi is off. Turn it on in Control Center to see signal strength."
            case "No link": return "Your Mac has no Wi-Fi signal reading. Join a Wi-Fi network to check the signal."
            case "—": return "Your Mac hasn’t reported this measurement yet. Some Wi-Fi connections don’t report every value."
            default: break
            }
        }
        switch self {
        case .wifiSignal:
            return "How strongly your Mac hears the router. dBm measures radio power. Closer to zero is stronger."
        case .wifiNoise:
            return "Other radio signals can drown out your router. More negative is quieter. Check the gap above the noise to see how well your signal stands out."
        case .wifiSNR:
            return "Your signal is " + value + " above the background noise. A bigger gap makes it easier for your Mac to hear the router."
        case .wifiRate:
            return "Speed from your Mac to the router in megabits per second. Older links can top out at 144 Mbps. Faster ones can reach 866–1,200 Mbps or more. Compare with your usual rate near the router. Network shows actual traffic."
        case .cpu:
            return "The share of time your Mac’s processor cores spent working between samples. Higher values mean the cores were busier."
        case .gpu:
            return "How busy the graphics processor is, as reported by your Mac. A dash means no reading is available. Some Macs don’t report GPU usage."
        case .download,.upload:
            let direction = self == .download ? "receiving" : "sending"
            return "How fast your Mac is " + direction + " data over Wi-Fi and Ethernet, averaged over the last five seconds. Sightbar reads local counters without running a speed test."
        case .dataToday:
            return "Data sent and received over Wi-Fi and Ethernet today while Sightbar was monitoring. Local transfers count too. The total resets at midnight."
        case .session:
            return "Data sent and received since monitoring started or you last reset the session. Resetting the session keeps today’s total."
        case .btConnected:
            return "Bluetooth devices currently connected to your Mac, including keyboards, mice and headphones."
        case .btPaired:
            return "Devices your Mac remembers, including devices that are currently disconnected."
        default: return nil
        }
    }
}

struct ReadingInfoButton:View {
    let metric:Recipe.Reading
    @Binding var selection:Recipe.Reading?
    let text:String
    private var selected:Bool { selection == metric }

    var body:some View {
        Button { selection = selected ? nil : metric } label: {
            Image(systemName:selected ? "info.circle.fill" : "info.circle")
                .font(.system(size:14,weight:.semibold))
                .foregroundStyle(selected ? Color.lime : Color.violet)
                .frame(width:24,height:24).contentShape(Rectangle())
        }
        .help(text)
        .accessibilityLabel((selected ? "Hide explanation for " : "Explain ") + metric.label)
        .accessibilityValue(selected ? text : "Collapsed")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct ReadingExplanation:View {
    let metric:Recipe.Reading
    let value:ReadingValue
    let text:String

    var body:some View {
        VStack(alignment:.leading,spacing:5) {
            HStack {
                Text(metric.label).fontWeight(.bold)
                Spacer()
                Text(value.detailText).monospacedDigit().fontWeight(.semibold)
            }.foregroundStyle(value.strength?.color ?? Color.lime)
            Text(text).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
            if let number = value.wifiNumber {
                ForEach(metric.wifiGuide,id:\.label) { row in
                    let current = row.range.contains(number)
                    HStack(spacing:5) {
                        Image(systemName:"checkmark").opacity(current ? 1 : 0)
                            .accessibilityHidden(true)
                        Text(row.label)
                        Spacer()
                        Text(row.bounds).monospacedDigit()
                    }
                    .foregroundStyle(current ? (value.strength?.color ?? Color.cream) : Color.dim)
                    .fontWeight(current ? .bold : .medium)
                    .accessibilityElement(children:.ignore)
                    .accessibilityLabel((current ? "Current range, " : "") + row.label + ", " + row.bounds)
                }
            }
        }
        .padding(11).frame(maxWidth:.infinity,alignment:.leading)
        .background(Color.lime.opacity(0.07),in:RoundedRectangle(cornerRadius:11))
        .accessibilityElement(children:.combine)
    }
}
