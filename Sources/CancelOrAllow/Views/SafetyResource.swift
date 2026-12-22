import Foundation

/// Outside help linked from the safety guide. Kept in one place so that links
/// are easy to review. Every link leads to an official or long-standing service.
struct SafetyResource: Identifiable {
    let title: String
    let detail: String
    let url: URL
    var id: URL { url }

    private init(_ title: String, _ detail: String, _ link: StaticString) {
        self.title = title
        self.detail = detail
        self.url = URL(string: "\(link)")!
    }

    static let projectPage = URL(string: "https://github.com/Dalexen/CancelOrAllow")!

    /// For deciding whether to open something.
    static let checking = [
        SafetyResource("VirusTotal", "Scan a download with dozens of antivirus engines. Files you upload are shared with security companies, so don't upload anything private.",
                       "https://www.virustotal.com/gui/home/upload"),
        SafetyResource("Safely open apps on your Mac", "Apple's explanation of these warnings.",
                       "https://support.apple.com/en-us/102445"),
    ]

    /// For when something has already gone wrong.
    static let recovering = [
        SafetyResource("Apple Support", "Talk to Apple about your Mac or Apple Account.",
                       "https://getsupport.apple.com/"),
        SafetyResource("If your Apple Account was compromised", "Apple's steps for taking your account back.",
                       "https://support.apple.com/en-us/102560"),
        SafetyResource("How to reinstall macOS", "The most reliable fix after serious malware.",
                       "https://support.apple.com/en-us/102655"),
        SafetyResource("Have I Been Pwned", "Check whether your email appears in known data breaches.",
                       "https://haveibeenpwned.com/"),
        SafetyResource("IdentityTheft.gov (US)", "A recovery plan if your identity was stolen.",
                       "https://www.identitytheft.gov/"),
        SafetyResource("FBI Internet Crime Complaint Center (US)", "Report online crime.",
                       "https://www.ic3.gov/"),
        SafetyResource("Report Fraud (UK)", "Report fraud and cybercrime.",
                       "https://www.reportfraud.police.uk/"),
        SafetyResource("Canadian Anti-Fraud Centre", "Report fraud in Canada.",
                       "https://antifraudcentre-centreantifraude.ca/"),
        SafetyResource("Europol (EU)", "Find where to report cybercrime in your country.",
                       "https://www.europol.europa.eu/report-a-crime/report-cybercrime-online"),
    ]
}
