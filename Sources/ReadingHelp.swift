import SwiftUI

// A reading owns its explanation even when mixed into a custom design.
// Use only the value approved for this row. No additional samples or requests.
extension Recipe.Reading {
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
            return "This is how strongly your Mac hears the router. dBm measures radio power. Closer to zero is stronger, so −50 dBm is stronger than −70 dBm."
        case .wifiNoise:
            return "Noise is stray radio energy on your Wi-Fi channel. A more negative number means less noise. For example, −95 dBm is quieter than −75 dBm."
        case .wifiSNR:
            return "Your Wi-Fi signal is " + value + " above the background noise. A larger gap makes it easier for your Mac to pick out the signal."
        case .wifiRate:
            return "This is the link speed from your Mac to your router. Mbps means megabits per second. The Network widget shows actual traffic."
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
    let value:String
    let text:String

    var body:some View {
        VStack(alignment:.leading,spacing:5) {
            HStack {
                Text(metric.label).fontWeight(.bold)
                Spacer()
                Text(value).monospacedDigit().fontWeight(.semibold)
            }.foregroundStyle(Color.lime)
            Text(text).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
        }
        .padding(11).frame(maxWidth:.infinity,alignment:.leading)
        .background(Color.lime.opacity(0.07),in:RoundedRectangle(cornerRadius:11))
        .accessibilityElement(children:.combine)
    }
}
