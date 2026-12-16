import Foundation
import JewelCore

/// Turns recognised bill text (one string per printed row) into a `ParsedBill`.
///
/// Heuristic and forgiving by design: Indian jewellery bills have no standard layout,
/// so we look for keywords ("Net Wt", "Making", "CGST", "HUID"…) and read the number *after* each label,
/// and we read item tables row by row (several items per bill are supported).
/// Anything we can't read is left empty for the user to fill in.
public struct BillParser: Sendable {
    public init() {}

    public func parse(text: String) -> ParsedBill {
        parse(lines: text.components(separatedBy: .newlines))
    }

    public func parse(lines rawLines: [String]) -> ParsedBill {
        parse(lines: rawLines, referenceDate: Date())
    }

    /// `referenceDate` is used to judge whether an undated bill's rate is per gram or per 10 g ("today").
    public func parse(lines rawLines: [String], referenceDate: Date) -> ParsedBill {
        var lines = rawLines.map(Self.normalise).map(Self.fixOCRDecimals).filter { !$0.isEmpty }
        var lower = lines.map { $0.lowercased() }
        var bill = ParsedBill()

        // 1. "Standard Rate of 24 Karat/22 Karat/… Gold Rs: 14388.97/13190.00/…" — the shop's rates that day.
        //    Read it, then hide that row so its numbers don't confuse purity / rate / amount detection.
        let published = standardRates(lower: lower)
        bill.billRates = published.rates
        for index in published.lineIndexes {
            lines[index] = ""
            lower[index] = ""
        }

        let footer = footerIndexes(lower: lower)
        let nameIndex = jewellerNameIndex(lines: lines, lower: lower)
        if let nameIndex { bill.jewellerName = Self.tidyName(lines[nameIndex]) }
        bill.billNumber = billNumber(lines: lines)
        let customer = customerName(lines: lines, lower: lower, skip: nameIndex)
        bill.customerName = customer?.name
        bill.billDate = billDate(lower: lower, footer: footer)
        bill.purity = purity(lower: lower, excluding: footer)

        var excluded = footer.union(partyIndexes(lower: lower, customer: customer))
        if let nameIndex { excluded.insert(nameIndex) }
        let body = lower.indices.filter { !footer.contains($0) }

        // 2. Item table: header row → item rows → totals.
        let table = tableRegion(lower: lower, excluding: footer)
        let referenceForRates = bill.billDate ?? referenceDate
        var items = itemRows(lines: lines, lower: lower, table: table, excluded: excluded,
                             billPurity: bill.purity, billRates: bill.billRates, date: referenceForRates)
        bill.huids = huids(lines: lines, excluding: footer, table: table)

        // 3. Labelled values ("Net Wt: 24.500", "Making 12% 17,787") — these always win over table guesses.
        let labelled = body.map { lower[$0] }
        readWeights(lower: labelled, into: &bill)
        if let rate = rate(lower: labelled, date: referenceForRates) {
            bill.ratePerGram = rate
            bill.ratePerGramSource = .printedOnItem
        }
        bill.goldValue = largestAmount(lower: labelled, patterns: Self.goldValuePatterns, excluding: [], minimum: 100)

        let making = charge(lower: labelled, patterns: Self.makingPatterns, excluding: ["gst", "tax"])
        bill.makingPercent = making.percent
        if let perGram = making.perGram, let net = bill.netWeight ?? items.first?.netWeight {
            bill.makingCharges = (perGram * net).rounded()
        } else {
            bill.makingCharges = making.amount
        }

        let wastage = charge(lower: labelled, patterns: Self.wastagePatterns, excluding: ["gst", "tax"])
        bill.wastagePercent = wastage.percent
        bill.wastageAmount = wastage.amount

        bill.stoneCharges = largestAmount(
            lower: labelled, patterns: Self.stoneChargePatterns,
            excluding: ["wt", "weight", "less", "gst", " ct", "carat"], requireNoWeightUnit: true, minimum: 50
        )

        let gst = gst(lower: labelled)
        bill.gstAmount = gst.amount
        bill.gstPercent = gst.percent
        bill.totalAmount = total(lower: labelled)
        readAdjustments(lower: labelled, into: &bill)

        // 4. Merge table items with the labelled values.
        merge(items: &items, into: &bill)
        if bill.grossWeight == nil, bill.netWeight == nil, items.isEmpty {
            // No labels and no table: weights written with a unit anywhere in the body ("Jhumka 22k 8.2 g").
            let all = body.filter { !excluded.contains($0) }
                .flatMap { Self.tokens(in: lower[$0]).filter { $0.unit == "g" && $0.value > 0 && $0.value < 5000 }.map(\.value) }
            let distinct = Array(Set(all)).sorted()
            if distinct.count == 1 {
                bill.netWeight = distinct[0]
            } else if distinct.count >= 2 {
                bill.grossWeight = distinct.last
                bill.netWeight = distinct.first
            }
        }
        if bill.netWeight == nil, let gross = bill.grossWeight {
            if let stone = bill.stoneWeight, stone < gross {
                bill.netWeight = ((gross - stone) * 1000).rounded() / 1000
            } else {
                bill.netWeight = gross
            }
        }

        // 5. Item type / description: the item table first, never names, addresses or footers.
        if bill.itemType == nil,
           let found = itemType(lines: lines, lower: lower, preferred: table.map { Array($0.rows) } ?? [], excluded: excluded) {
            bill.itemType = found.type
            bill.itemDescription = found.description
            if !items.isEmpty, items[0].itemType == nil {
                items[0].itemType = found.type
                items[0].description = items[0].description ?? found.description
            }
        }
        if bill.huid == nil { bill.huid = bill.huids.first }
        if !items.isEmpty, items[0].huid == nil { items[0].huid = bill.huid }

        // 6. No rate printed against the item: offer the shop's board rate, clearly marked as such.
        if bill.ratePerGram == nil, let purity = bill.purity, let board = bill.billRates[purity] {
            bill.ratePerGram = board
            bill.ratePerGramSource = .publishedBoardRate
            if !items.isEmpty, items[0].ratePerGram == nil {
                items[0].ratePerGram = board
                items[0].ratePerGramSource = .publishedBoardRate
            }
        }
        bill.items = items
        return bill
    }

    // MARK: - Patterns

    static let grossPatterns = [#"gross\s*\.?\s*(wt|weight)?"#, #"\bg\.?\s?wt\b"#, #"\bgr\.?\s?wt\b"#, #"\bgwt\b"#]
    static let netPatterns = [#"\bnet\s*\.?\s*(wt|weight)"#, #"\bnet\s*metal\s*(wt|weight)?"#, #"\bn\.?\s?wt\b"#, #"\bnt\.?\s?wt\b"#, #"\bnwt\b"#]
    static let stoneWeightPatterns = [#"\bstone\s*\.?\s*(wt|weight)"#, #"\bst\.?\s?wt\b"#, #"\bless\s*\.?\s*(wt|weight)\b"#, #"\bless\s*:?\s*stone"#, #"\bdia(mond)?\.?\s*(wt|weight)"#]
    static let ratePatterns = [#"\brate\b"#, #"per\s*(g|gm|gms|gram)\b"#, #"/\s*(g|gm|gms|gram)\b"#]
    static let goldValuePatterns = [#"gold\s*(value|amount|amt)"#, #"metal\s*(value|amount|amt)"#, #"value\s*of\s*gold"#]
    static let makingPatterns = [#"\bmaking"#, #"\bm\.\s?c\.?(?![a-z])"#, #"\bmc\b"#, #"\blabou?r\b"#, #"\bmkg\b"#]
    static let wastagePatterns = [#"\bwastage"#, #"\bwestage"#, #"\bv\.\s?a\.?(?![a-z])"#, #"\bva\b"#, #"value\s*addition"#, #"\bwst\b"#]
    static let stoneChargePatterns = [#"\bstones?\b"#, #"\bdiamonds?\b"#, #"\bkundan\b"#, #"\bbeads\b"#, #"\bpearls?\b"#]
    static let totalPatternsStrong = [
        #"grand\s*total"#, #"net\s*payable"#, #"amount\s*payable"#, #"total\s*payable"#, #"net\s*amount"#,
        #"net\s*amt"#, #"invoice\s*(total|value|amount)"#, #"bill\s*amount"#, #"total\s*amount"#, #"final\s*amount"#,
    ]
    static let totalPatternsWeak = [#"\btotal\b"#]
    static let totalExclusions = [
        #"sub\s*-?\s*total"#, #"total\s*(wt|weight|gst|tax|qty|pcs|gms?)"#, #"taxable"#, #"in\s*words"#,
        #"please\s*note|includes"#, #"total\s*other\s*charges"#, #"round"#,
    ]
    /// A karat mark: "22K", "22 KT", "22 Karat", "24Karat". Never "0.18 ct" (diamond carats) or "18.5".
    static let karatPattern = #"(?<![0-9.,])(24|23|22|20|18|14|9)(?![0-9]|[.,][0-9])\s*(?:k|kt|kt\.|karat|carat|krt|kar)\b"#
    static let hallmarkPattern = #"(?<![0-9.,])(999|995|958|916|833|750|585|375)(?![0-9]|[.,][0-9])"#
    static let hallmarkContext = #"purity|hallmark|\bbis\b|huid|\bkt\b|gold|fine|\bhm\b|\bkdm\b"#

    // MARK: - Lines

    static func normalise(_ line: String) -> String {
        let collapsed = line.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return collapsed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Text recognition often prints a decimal point as a comma: "14388,97", "226,63", and weights "1,000" (= 1.000).
    /// Indian thousands commas ("1,25,000", "15,562.00", "61,500") are left alone; clean text is never changed.
    static func fixOCRDecimals(_ line: String) -> String {
        var text = line
        let rules: [(String, String)] = [
            (#"(?<![0-9,.])([0-9]{4,}),([0-9]{2})(?![0-9,])"#, "$1.$2"),                    // 14388,97 → 14388.97
            (#"(?<![0-9,.])([0-9]{1,3}),([0-9]{2})(?![0-9,])"#, "$1.$2"),                    // 226,63 → 226.63
            (#"(?<![0-9,.])([0-9]),([0-9]{3})(?=\s+[0-9]\.[0-9]{3}(?![0-9]))"#, "$1.$2"),   // 1,000 0.000 → 1.000
            (#"(?<=(?<![0-9,.])[0-9]\.[0-9]{3}\s)([0-9]),([0-9]{3})(?![0-9,.])"#, "$1.$2"), // 0.000 1,000 → 1.000
        ]
        for (pattern, template) in rules {
            text = text.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
        }
        return text
    }

    static func tidyName(_ line: String) -> String {
        let letters = line.filter(\.isLetter)
        let isAllCaps = !letters.isEmpty && letters == letters.uppercased()
        return isAllCaps ? line.capitalized : line
    }

    /// Numbered footnotes, terms, signatures, office addresses — never item or amount data.
    func footerIndexes(lower: [String]) -> Set<Int> {
        let footer = #"^\W*[0-9]{1,2}\s*[.,)]\s+[a-z|]|please\s*note|terms\s*(and|&)\s*conditions|\be\s*&\s*o\s*e\b|regd\.?\s*office|declaration|thank\s*you|subject\s*to|jurisdiction|in\s*words|signat|overleaf|cognizance|computer\s*generated"#
        var result = Set<Int>()
        for (index, line) in lower.enumerated() where Patterns.matches(line, footer) {
            if Self.tokens(in: line).contains(where: { $0.decimals == 3 }) { continue } // "1. Gold chain 10.500 …"
            result.insert(index)
        }
        return result
    }

    // MARK: - Jeweller / bill number / date / HUID

    func jewellerNameIndex(lines: [String], lower: [String]) -> Int? {
        let skip = #"tax\s*invoice|invoice|retail|\bbill\b|estimate|gstin|phone|mob|tel\b|e-?mail|www|cash\s*memo|original|duplicate|\bcopy\b|address|\broad\b|customer|^\W*$"#
        let prefer = #"jewel|gold|ornament|\bsons\b|&\s*co|\bbros|diamond|zaveri|jhaveri|\bsoni\b|bullion|\bltd\b|limited|pvt"#
        var firstCandidate: Int?
        for index in lines.indices.prefix(8) {
            let line = lower[index]
            let letterCount = line.filter(\.isLetter).count
            let digitCount = line.filter(\.isNumber).count
            guard letterCount >= 4, digitCount <= 2, !Patterns.matches(line, skip) else { continue }
            if Patterns.matches(line, prefer) { return index }
            if firstCandidate == nil, index < 4 { firstCandidate = index }
        }
        return firstCandidate
    }

    func billNumber(lines: [String]) -> String? {
        let pattern = #"(?:invoice|inv|bill|memo|receipt)\s*\.?\s*(?:no|number|num|#)\s*\.?\s*[:\-#]?\s*([A-Za-z0-9][A-Za-z0-9/\-]*)"#
        for line in lines {
            if let value = Patterns.firstCapture(line, pattern, caseInsensitive: true),
               value.contains(where: \.isNumber) {
                return value
            }
        }
        // Codes like "DOC/I/MAB/998" printed next to "Tax Invoice" without a "No." label.
        let code = #"(?<![A-Za-z0-9/])([A-Z]{2,}[A-Z0-9]*(?:[/\-]+[A-Z0-9]+){2,})"#
        for line in lines where Patterns.matches(line, #"invoice|\bbill\b|\bdate\b"#, caseInsensitive: true) {
            if let value = Patterns.firstCapture(line, code), value.contains(where: \.isNumber), !value.contains("GSTIN") {
                return value
            }
        }
        return nil
    }

    /// A "Date:" line first; otherwise only the bill's header area (first 15 rows), never footers.
    func billDate(lower: [String], footer: Set<Int> = []) -> Date? {
        let candidates = lower.indices.filter { !footer.contains($0) }
        let dateLines = candidates.filter { Patterns.matches(lower[$0], #"\bdate\b|\bdt\b|dated"#) }
        for index in dateLines + candidates.prefix(15) {
            if let date = Self.date(in: lower[index]) { return date }
        }
        return nil
    }

    static func date(in line: String) -> Date? {
        let numeric = #"(?<![0-9.])([0-3]?[0-9])[/\-.]([01]?[0-9])[/\-.]((?:19|20)?[0-9]{2})(?![0-9])"#
        if let groups = Patterns.captures(line, numeric), groups.count == 3,
           let day = Int(groups[0]), let month = Int(groups[1]), let year = Int(groups[2]) {
            if let date = makeDate(day: day, month: month, year: year) { return date }
        }
        let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        let textual = #"(?<![0-9])([0-3]?[0-9])(?:st|nd|rd|th)?[\s\-.]*(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*[\s\-.,']*((?:19|20)?[0-9]{2})(?![0-9])"#
        if let groups = Patterns.captures(line, textual), groups.count == 3,
           let day = Int(groups[0]), let monthIndex = months.firstIndex(of: groups[1]), let year = Int(groups[2]) {
            return makeDate(day: day, month: monthIndex + 1, year: year)
        }
        return nil
    }

    /// Noon IST on that day, so the calendar day is the same in every Indian time zone context.
    static func makeDate(day: Int, month: Int, year: Int) -> Date? {
        guard (1...31).contains(day), (1...12).contains(month) else { return nil }
        let fullYear = year < 100 ? 2000 + year : year
        guard (1950...2100).contains(fullYear) else { return nil }
        var components = DateComponents()
        components.day = day
        components.month = month
        components.year = fullYear
        components.hour = 12
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata") ?? TimeZone(secondsFromGMT: 19_800)!
        guard let date = calendar.date(from: components),
              calendar.component(.day, from: date) == day else { return nil }
        return date
    }

    static let huidStopWords: Set<String> = ["NUMBER", "CHARGE", "HUIDNO", "DETAIL", "STATUS"]

    /// Every HUID: after a "HUID" label (several may follow one label), or in a HUID column of the item table.
    func huids(lines: [String], excluding footer: Set<Int>, table: TableRegion?) -> [String] {
        var found: [String] = []
        func add(_ code: String) { if !found.contains(code) { found.append(code) } }
        for (index, line) in lines.enumerated() where !footer.contains(index) {
            let upper = line.uppercased()
            guard let label = Patterns.firstMatchRange(upper, #"HUID\s*(?:NO|NUMBER|CODE|ID|S)?\s*\.?\s*[:\-#]?"#) else { continue }
            for code in Self.huidCodes(in: String(upper[label.upperBound...])) { add(code) }
        }
        if let table, table.columns.contains(where: { $0.kind == .huid }) {
            for index in table.rows {
                for code in Self.huidCodes(in: lines[index].uppercased()) where code.contains(where: \.isNumber) { add(code) }
            }
        }
        return found
    }

    static func huidCodes(in upper: String) -> [String] {
        Patterns.allMatches(upper, #"(?<![A-Z0-9])[A-Z0-9]{6}(?![A-Z0-9])"#).filter { code in
            code.contains(where: \.isLetter) && !huidStopWords.contains(code)
        }
    }

    // MARK: - Customer name

    static let honorifics: Set<String> = ["mr", "mrs", "ms", "miss", "smt", "shri", "shree", "sri", "kumari", "km", "dr"]

    /// "Customer Name : Asha Patel", "CUSTOMER DETAILS: Asha Patel", "Billed to: …", or the line under "Customer Details".
    /// Phone numbers, addresses and IDs on the same row are cut off — only the name is kept.
    func customerName(lines: [String], lower: [String], skip: Int?) -> (name: String, labelIndex: Int, nameIndex: Int)? {
        for index in lines.indices where index != skip {
            let line = lines[index]
            guard let rest = Patterns.firstCapture(line, Self.customerLabel, caseInsensitive: true)
                ?? Patterns.firstCapture(line, Self.billedToLabel, caseInsensitive: true) else { continue }
            if let name = Self.cleanName(rest) { return (name, index, index) }
            // Label alone on its row ("CUSTOMER DETAILS:") — the name is on the next row.
            if index + 1 < lines.count, let name = Self.cleanName(lines[index + 1]) { return (name, index, index + 1) }
        }
        return nil
    }

    static let customerLabel = #"(?:customer|buyer|client|party|purchaser)\s*(?:name|details|detail)?\s*[:\-]\s*(.*)$"#
    static let billedToLabel = #"^(?:name|billed\s*to|bill\s*to|sold\s*to)\s*[:\-]\s*(.*)$"#

    static func cleanName(_ raw: String) -> String? {
        var text = raw
        // Stop at anything that isn't part of a name: digits, other labels, the shop's signature block.
        if let cut = Patterns.firstMatchPosition(text, #"[0-9:@|]|\b(for|customer|signature|phone|mob|mobile|tel|date|gstin|pan|address|authori[sz]ed|state|city|pin)\b"#, caseInsensitive: true) {
            text = String(text.prefix(cut))
        }
        text = text.replacingOccurrences(of: #"[^A-Za-z .']"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
        let words = text.split(separator: " ").map(String.init)
            .filter { !honorifics.contains($0.lowercased().trimmingCharacters(in: .punctuationCharacters)) }
        let letters = words.joined().filter(\.isLetter).count
        guard (2...40).contains(letters), words.count <= 5,
              !Patterns.matches(text, #"\b(copy|details|name|original|duplicate|invoice)\b"#, caseInsensitive: true) else { return nil }
        return words.joined(separator: " ").capitalized
    }

    /// Rows that describe people and places (customer, addresses, contact details) — never items.
    func partyIndexes(lower: [String], customer: (name: String, labelIndex: Int, nameIndex: Int)?) -> Set<Int> {
        let party = #"customer|buyer|client|purchaser|billed\s*to|bill\s*to|sold\s*to|^name\b|\bm/s\b|\bmr\.?\s|\bmrs\.?\s|\bsmt\.?\s|\bshri\s|phone|mobile|\bmob\b|\btel\b|e-?mail|gstin|\bpan\b|state\s*code|\bpin\s*(code)?\b|\baddress\b|\broad\b|\brd\b|nagar|street|\bmarg\b|\bopp\b|bazaa?r|market|chowk|colony|society|\bdist\b|\bcity\b"#
        var result = Set<Int>()
        for (index, line) in lower.enumerated() where Patterns.matches(line, party) { result.insert(index) }
        if let customer {
            result.insert(customer.labelIndex)
            result.insert(customer.nameIndex)
            let name = customer.name.lowercased()
            for (index, line) in lower.enumerated() where line == name { result.insert(index) }
        }
        return result
    }

    // MARK: - Purity / type

    func purity(lower: [String], excluding: Set<Int> = []) -> Purity? {
        for (index, line) in lower.enumerated() where !excluding.contains(index) {
            if let purity = Self.karat(in: line) { return purity }
        }
        for (index, line) in lower.enumerated() where !excluding.contains(index) {
            if let purity = Self.hallmark(in: line, requireContext: true) { return purity }
        }
        return nil
    }

    static func karat(in line: String) -> Purity? {
        Patterns.firstCapture(line, karatPattern).flatMap(Int.init).flatMap(Purity.init(karat:))
    }

    static func hallmark(in line: String, requireContext: Bool) -> Purity? {
        guard let code = Patterns.firstCapture(line, hallmarkPattern) else { return nil }
        if requireContext && !Patterns.matches(line, hallmarkContext) { return nil }
        return Purity(hallmark: code)
    }

    /// Short words that are also names or surnames ("Nath", "Bali", "Har", "Payal") need item context on the row.
    static func isAmbiguous(_ keyword: String) -> Bool {
        keyword.count <= 5 || ["lucky", "kundal", "sikka", "kangan", "jhumki", "jhumka", "payal"].contains(keyword)
    }

    static let itemContext = #"[0-9]|gold|silver|karat|\bkt\b|hallmark|\bbis\b|jewel|ornament|diamond|\bpcs?\b|\bqty\b|\bpair\b"#

    /// Looks in the item table rows first, then the rest of the bill — skipping names, addresses and footers.
    func itemType(lines: [String], lower: [String], preferred: [Int], excluded: Set<Int>) -> (type: JewelleryType, description: String)? {
        let preferredSet = Set(preferred)
        let order = preferred + lower.indices.filter { !preferredSet.contains($0) }
        for index in order where !excluded.contains(index) {
            let line = lower[index]
            guard !line.isEmpty else { continue }
            if let type = Self.jewelleryType(in: line, trusted: preferredSet.contains(index)) {
                return (type, Self.describe(lines[index]))
            }
        }
        return nil
    }

    static func jewelleryType(in line: String, trusted: Bool) -> JewelleryType? {
        let hasContext = trusted || Patterns.matches(line, itemContext)
        for type in JewelleryType.matchOrder {
            for keyword in type.billKeywords {
                if isAmbiguous(keyword) && !hasContext { continue }
                let escaped = NSRegularExpression.escapedPattern(for: keyword)
                if Patterns.matches(line, "\\b" + escaped + "s?\\b") { return type }
            }
        }
        return nil
    }

    static func describe(_ line: String) -> String {
        let withoutNumbers = line.replacingOccurrences(of: #"[0-9][0-9,.]*\s*(%|g|gm|gms|k|kt)?\b"#, with: " ", options: .regularExpression)
        let cleaned = withoutNumbers
            .replacingOccurrences(of: #"[₹|:*@]"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"(?<!\S)[A-Za-z]{1,2}(?!\S)"#, with: " ", options: .regularExpression) // stray "IN", "N"
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
        return tidyName(String(cleaned.prefix(40)))
    }

    // MARK: - Number tokens

    struct NumberToken: Equatable {
        var value: Double
        var text: String
        /// Digits after the decimal point.
        var decimals: Int
        /// "g", "ct" or "%" when the number carries a unit.
        var unit: String?
        var isPercent: Bool { unit == "%" }
        var isWeightUnit: Bool { unit == "g" || unit == "ct" }
        /// Grams, converting carats (1 ct = 0.2 g).
        var grams: Double { unit == "ct" ? (value * 0.2 * 1000).rounded() / 1000 : value }
    }

    /// Stand-alone numbers in reading order. Ignores digits glued to letters ("GSTIN", "1N", "22K", "24Karat").
    static func tokens(in line: String) -> [NumberToken] {
        let pattern = #"(?<![0-9A-Za-z,])(?<![0-9]\.)((?:[0-9]{1,3}(?:,[0-9]{2,3})+|[0-9]+)(?:\.[0-9]+)?)(?![0-9])\s*(%|grams?|grms?|gms?|gm|gr|g|cts?|carats?)?(?![A-Za-z0-9])"#
        guard let regex = Patterns.compile(pattern, caseInsensitive: true) else { return [] }
        let range = NSRange(line.startIndex..., in: line)
        return regex.matches(in: line, range: range).compactMap { match in
            guard let numberRange = Range(match.range(at: 1), in: line) else { return nil }
            let text = String(line[numberRange])
            guard let value = NumberParsing.double(from: text) else { return nil }
            let decimals = text.firstIndex(of: ".").map { text.distance(from: $0, to: text.endIndex) - 1 } ?? 0
            var unit: String?
            if let unitRange = Range(match.range(at: 2), in: line) {
                let raw = line[unitRange].lowercased()
                unit = raw == "%" ? "%" : (raw.hasPrefix("c") ? "ct" : "g")
            }
            return NumberToken(value: value, text: text, decimals: decimals, unit: unit)
        }
    }

    /// Numbers on a line in reading order (values only).
    static func numbers(in line: String) -> [Double] { tokens(in: line).map(\.value) }

    static func percents(in line: String) -> [Double] {
        Patterns.allCaptures(line, #"([0-9]+(?:\.[0-9]+)?)\s*%"#).compactMap { Double($0) }
    }

    /// The first non-percent number after the first match of any of `patterns`.
    static func tokenAfterLabel(_ line: String, patterns: [String]) -> NumberToken? {
        for pattern in patterns {
            guard let label = Patterns.firstMatchRange(line, pattern) else { continue }
            if let token = tokens(in: String(line[label.upperBound...])).first(where: { !$0.isPercent }) { return token }
        }
        return nil
    }

    // MARK: - Weights

    func readWeights(lower: [String], into bill: inout ParsedBill) {
        bill.grossWeight = weight(lower: lower, patterns: Self.grossPatterns)
        bill.netWeight = weight(lower: lower, patterns: Self.netPatterns)
        bill.stoneWeight = weight(lower: lower, patterns: Self.stoneWeightPatterns)

        if bill.grossWeight == nil || bill.netWeight == nil {
            readWeightTable(lower: lower, into: &bill)
        }
    }

    /// The number right after a weight label ("Gross Wt: 25.350 Net Wt: 24.500" → each its own value).
    func weight(lower: [String], patterns: [String]) -> Double? {
        for line in lower where patterns.contains(where: { Patterns.matches(line, $0) }) {
            if Patterns.matches(line, #"\btotal\b"#) && !Patterns.matches(line, #"^\s*(gross|net|stone)"#) { continue }
            if let token = Self.tokenAfterLabel(line, patterns: patterns), token.value < 5000,
               token.isWeightUnit || token.decimals > 0 || token.value < 1000 {
                return token.grams
            }
        }
        return nil
    }

    /// Handles a header row such as "Gross Wt  Stone Wt  Net Wt" with the values on the next row.
    func readWeightTable(lower: [String], into bill: inout ParsedBill) {
        for (index, line) in lower.enumerated() where index + 1 < lower.count {
            guard Self.tokens(in: line).isEmpty else { continue }
            var columns: [(position: Int, kind: Int)] = []
            for (kind, patterns) in [Self.grossPatterns, Self.stoneWeightPatterns, Self.netPatterns].enumerated() {
                for pattern in patterns {
                    if let position = Patterns.firstMatchPosition(line, pattern) {
                        columns.append((position, kind))
                        break
                    }
                }
            }
            guard columns.count >= 2 else { continue }
            columns.sort { $0.position < $1.position }
            let values = Self.tokens(in: lower[index + 1])
                .filter { !$0.isPercent && $0.value >= 0 && $0.value < 5000 && ($0.decimals > 0 || $0.isWeightUnit) }
            guard values.count == columns.count else { continue }
            for (offset, column) in columns.enumerated() {
                let value = values[offset].grams
                switch column.kind {
                case 0: if bill.grossWeight == nil { bill.grossWeight = value }
                case 1: if bill.stoneWeight == nil { bill.stoneWeight = value }
                default: if bill.netWeight == nil { bill.netWeight = value }
                }
            }
            return
        }
    }

    // MARK: - Amounts

    /// Approximate average 24K (999) price per gram in India by year — only used to tell a per-gram rate from a
    /// per-10-gram rate when the bill doesn't say. Generous ranges around it keep this robust.
    static let averageRate24kByYear: [Int: Double] = [
        2000: 450, 2005: 700, 2008: 1250, 2010: 1850, 2011: 2600, 2012: 3100, 2013: 3000, 2014: 2800,
        2015: 2700, 2016: 3000, 2017: 3000, 2018: 3200, 2019: 3900, 2020: 5000, 2021: 4900, 2022: 5300,
        2023: 6100, 2024: 7700, 2025: 10_500, 2026: 14_000,
    ]

    static func plausiblePerGram(on date: Date) -> ClosedRange<Double> {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata") ?? .current
        let year = calendar.component(.year, from: date)
        let known = averageRate24kByYear.keys.sorted()
        let base: Double
        if let exact = averageRate24kByYear[year] {
            base = exact
        } else if let last = known.last, year > last {
            base = averageRate24kByYear[last]! * pow(1.3, Double(min(year - last, 10)))
        } else {
            let below = known.last { $0 < year } ?? known.first!
            base = averageRate24kByYear[below]!
        }
        return (base * 0.3)...(base * 1.8)
    }

    /// Normalises a printed rate to per gram: explicit "per 10 g" labels first, else by plausibility for the date.
    static func perGramRate(_ value: Double, line: String, date: Date) -> Double? {
        let perTen = Patterns.matches(line, #"10\s*(g|gm|gms|gram|grams)\b|per\s*10\b|/\s*10\s*g"#)
        if perTen { return value / 10 }
        let perGram = plausiblePerGram(on: date)
        if perGram.contains(value) { return value }
        if (perGram.lowerBound * 10...perGram.upperBound * 10).contains(value) { return value / 10 }
        return nil
    }

    func rate(lower: [String], date: Date) -> Double? {
        for line in lower where Self.ratePatterns.contains(where: { Patterns.matches(line, $0) }) {
            if Patterns.matches(line, #"gst|tax|making|\bmc\b|wastage|labou?r"#) { continue }
            let after: String
            if let label = Patterns.firstMatchRange(line, #"\brate\b"#) {
                after = String(line[label.upperBound...])
            } else {
                after = line
            }
            for token in Self.tokens(in: after) where !token.isPercent && !token.isWeightUnit {
                if let rate = Self.perGramRate(token.value, line: line, date: date) { return rate }
            }
        }
        return nil
    }

    func largestAmount(lower: [String], patterns: [String], excluding: [String],
                       requireNoWeightUnit: Bool = false, minimum: Double = 1) -> Double? {
        for line in lower where patterns.contains(where: { Patterns.matches(line, $0) }) {
            if excluding.contains(where: { line.contains($0) }) { continue }
            let tokens = Self.tokens(in: line)
            if requireNoWeightUnit && tokens.contains(where: \.isWeightUnit) { continue }
            let amounts = tokens.filter { !$0.isPercent && !$0.isWeightUnit && $0.value >= minimum }.map(\.value)
            if let max = amounts.max() { return max }
        }
        return nil
    }

    struct Charge { var amount: Double?; var percent: Double?; var perGram: Double? }

    func charge(lower: [String], patterns: [String], excluding: [String]) -> Charge {
        var result = Charge()
        for line in lower where patterns.contains(where: { Patterns.matches(line, $0) }) {
            if excluding.contains(where: { line.contains($0) }) { continue }
            let tokens = Self.tokens(in: line)
            if result.percent == nil, let percent = tokens.first(where: \.isPercent)?.value, percent > 0, percent < 100 {
                result.percent = percent
            }
            let isPerGram = Patterns.matches(line, #"(/|per)\s*(g|gm|gms|gram)\b"#)
            let amounts = tokens.filter { !$0.isPercent && !$0.isWeightUnit && $0.value > 0 }.map(\.value)
            if isPerGram, result.perGram == nil, let first = amounts.first {
                result.perGram = first
                if let other = amounts.dropFirst().max(), other > first { result.amount = other }
            } else if result.amount == nil, let max = amounts.max(), max >= 10 || result.percent == nil {
                result.amount = max
            }
            if result.amount != nil || result.percent != nil { break }
        }
        return result
    }

    func gst(lower: [String]) -> (amount: Double?, percent: Double?) {
        let candidates = lower.filter { line in
            Patterns.matches(line, #"gst|tax"#) && !Patterns.matches(line, #"gstin|gst\s*no|gst\s*number|gst\s*in\b|taxable|tax\s*invoice|pan\b"#)
        }
        func amountAndPercent(_ line: String) -> (Double?, Double?) {
            let tokens = Self.tokens(in: line)
            let amounts = tokens.filter { !$0.isPercent && $0.value >= 10 }.map(\.value)
            return (amounts.max(), tokens.first(where: \.isPercent)?.value)
        }
        if let line = candidates.last(where: { Patterns.matches($0, #"total\s*(gst|tax)|(gst|tax)\s*total|gst\s*amount|tax\s*amount"#) }) {
            let (amount, percent) = amountAndPercent(line)
            if amount != nil { return (amount, percent) }
        }
        var sum = 0.0
        var percentSum = 0.0
        var found = false
        for line in candidates where Patterns.matches(line, #"\b[cs]gst\b|\bigst\b|\butgst\b"#) {
            let (amount, percent) = amountAndPercent(line)
            if let amount { sum += amount; found = true }
            if let percent { percentSum += percent }
        }
        if found { return (MoneyRounding.paise(sum), percentSum > 0 ? percentSum : nil) }
        if let line = candidates.first(where: { Patterns.matches($0, #"\bgst\b"#) }) {
            return amountAndPercent(line)
        }
        return (nil, nil)
    }

    func total(lower: [String]) -> Double? {
        for patterns in [Self.totalPatternsStrong, Self.totalPatternsWeak] {
            let matches = lower.filter { line in
                patterns.contains(where: { Patterns.matches(line, $0) })
                    && !Self.totalExclusions.contains(where: { Patterns.matches(line, $0) })
            }
            for line in matches.reversed() {
                let amounts = Self.tokens(in: line).filter { !$0.isPercent && !$0.isWeightUnit && $0.value >= 10 }
                if let max = amounts.map(\.value).max() {
                    return max
                }
            }
        }
        return nil
    }

    /// Discount, old-gold exchange, hallmarking, other charges and round-off — each read right after its label.
    func readAdjustments(lower: [String], into bill: inout ParsedBill) {
        func amount(_ patterns: [String], skip: String? = nil) -> Double? {
            for line in lower where patterns.contains(where: { Patterns.matches(line, $0) }) {
                if let skip, Patterns.matches(line, skip) { continue }
                if let token = Self.tokenAfterLabel(line, patterns: patterns), !token.isWeightUnit { return token.value }
            }
            return nil
        }
        bill.discount = amount([#"\bdiscount\b"#, #"\bdisc\.?(?![a-z])"#])
        bill.oldGoldExchange = amount([#"old\s*gold"#, #"\bexchange\b"#, #"\burd\b"#, #"old\s*ornaments?"#],
                                      skip: #"\brate\b"#)
        bill.hallmarkingCharges = amount([#"hallmark(ing)?\s*(charges?|fees?)"#, #"\bhm\s*charges?"#])
        bill.otherCharges = amount([#"total\s*other\s*charges(\s*value)?"#]) ?? amount([#"other\s*charges?"#, #"packing\s*charges?"#])
        if let line = lower.first(where: { Patterns.matches($0, #"round\s*-?\s*(off|ed)|rounding|\br\s*/\s*o\b"#) }),
           let label = Patterns.firstMatchRange(line, #"round\s*-?\s*(off|ed)|rounding|\br\s*/\s*o\b"#) {
            let rest = String(line[label.upperBound...])
            if let token = Self.tokens(in: rest).first(where: { !$0.isPercent }) {
                let negative = Patterns.matches(rest, #"\(\s*-\s*\)|^\s*[:\s]*[-−]|\bless\b"#)
                bill.roundOff = negative ? -token.value : token.value
            }
        }
    }

    // MARK: - Published rates

    /// Finds rows like "Standard Rate of 24 Karat/22 Karat/18 Karat/14 Karat Gold Rs: 14388.97 Rs/13190.00 Rs/…".
    func standardRates(lower: [String]) -> (rates: [Purity: Double], lineIndexes: [Int]) {
        var rates: [Purity: Double] = [:]
        var indexes: [Int] = []
        for (index, line) in lower.enumerated() {
            guard Patterns.matches(line, #"standard\s*rate|board\s*rate|today'?s\s*rate|rate\s*of"#) else { continue }
            // Only the gold part: stop at platinum / silver.
            var goldPart = line
            if let cut = Patterns.firstMatchPosition(line, #"platinum|silver"#) {
                goldPart = String(line.prefix(cut))
            }
            let karats = Patterns.allCaptures(goldPart, Self.karatPattern).compactMap { Int($0) }.compactMap(Purity.init(karat:))
            guard karats.count >= 2 else { continue }
            let values = Self.tokens(in: goldPart).filter { !$0.isPercent && $0.value >= 1000 && $0.value <= 1_000_000 }.map(\.value)
            guard values.count >= karats.count else { continue }
            for (purity, value) in zip(karats, values) where rates[purity] == nil {
                rates[purity] = value
            }
            indexes.append(index)
        }
        return (rates, indexes)
    }

    // MARK: - Item table

    enum ColumnKind: Equatable {
        case serial, purity, hsn, quantity, gross, stone, net, rate, making, wastage, stoneCharge, gst, discount, amount, huid
        /// Columns that hold a plain number in every row.
        var isNumeric: Bool { ![.purity, .huid, .serial, .hsn, .quantity].contains(self) }
    }

    struct Column: Equatable { var kind: ColumnKind; var position: Int }

    struct TableRegion: Equatable {
        var header: Int
        var columns: [Column]
        /// Row indexes between the header and the totals.
        var rows: Range<Int>
    }

    static let columnPatterns: [(ColumnKind, String)] = [
        (.serial, #"\bs\.?\s?no\b|\bsl\.?\b|\bsr\.?\b"#),
        (.purity, #"purity|karat|\bkt\b|fineness"#),
        (.hsn, #"\bhsn\b"#),
        (.quantity, #"\bqty\b|\bpcs\b|quantity"#),
        (.stone, #"stone\s*(wt|weight)|\bst\.?\s?wt\b|less\s*(wt|weight)|dia\.?\s*(wt|weight)"#),
        (.gross, #"gross|\bg\.?\s?wt\b|\bgr\.?\s?wt\b"#),
        (.net, #"\bnet\s*(wt|weight)|\bn\.?\s?wt\b|net\s*metal"#),
        (.rate, #"\brate\b"#),
        (.making, #"\bmaking|\bmc\b|\blabou?r\b|\bm\.\s?c\b"#),
        (.wastage, #"wastage|\bva\b|\bv\.a\b"#),
        (.stoneCharge, #"stone\s*(amt|amount|value|charges?)|dia\.?\s*(amt|amount|value)"#),
        (.gst, #"\b[cs]gst\b|\bigst\b"#),
        (.discount, #"discount"#),
        (.huid, #"\bhuid\b"#),
        (.amount, #"\bamount\b|\bamt\b|\bvalue\b"#),
    ]

    static func columns(in header: String) -> [Column] {
        var columns: [Column] = []
        for (kind, pattern) in columnPatterns {
            for range in Patterns.allMatchRanges(header, pattern) {
                let position = header.distance(from: header.startIndex, to: range.lowerBound)
                // A stone-weight label also contains "wt"; don't let "gross" etc. claim the same spot twice.
                if columns.contains(where: { abs($0.position - position) < 2 }) { continue }
                columns.append(Column(kind: kind, position: position))
                if kind != .gst { break } // CGST + SGST are two columns
            }
        }
        return columns.sorted { $0.position < $1.position }
    }

    func tableRegion(lower: [String], excluding footer: Set<Int>) -> TableRegion? {
        let end = #"\btotal\b|sub\s*-?\s*total|taxable|\bcgst\b|\bsgst\b|\bigst\b|in\s*words|grand|payable|round\s*off"#
        for (index, line) in lower.enumerated() where !footer.contains(index) {
            let columns = Self.columns(in: line)
            let distinct = Set(columns.map { "\($0.kind)" })
            guard distinct.count >= 3, columns.contains(where: { [.gross, .net].contains($0.kind) }),
                  !Self.tokens(in: line).contains(where: { !$0.isPercent && $0.decimals >= 2 }) else { continue }
            var last = index + 1
            while last < lower.count {
                let row = lower[last]
                let hasNumbers = Self.tokens(in: row).contains { !$0.isPercent }
                if footer.contains(last) || (hasNumbers && Patterns.matches(row, end)) { break }
                last += 1
            }
            return TableRegion(header: index, columns: columns, rows: (index + 1)..<last)
        }
        return nil
    }

    /// HSN codes (chapter 71: "7113", "71141910") and serial numbers are not amounts.
    static func isCodeLike(_ token: NumberToken) -> Bool {
        token.decimals == 0 && token.unit == nil && token.text.count >= 4 && !token.text.contains(",") && token.text.hasPrefix("71")
    }

    func itemRows(lines: [String], lower: [String], table: TableRegion?, excluded: Set<Int>,
                  billPurity: Purity?, billRates: [Purity: Double], date: Date) -> [ParsedItem] {
        let candidateRows: [Int]
        if let table {
            candidateRows = Array(table.rows)
        } else {
            // No header: rows with at least two 3-decimal weights and an amount.
            candidateRows = lower.indices.filter { index in
                guard !excluded.contains(index), !Patterns.matches(lower[index], #"\btotal\b"#) else { return false }
                let tokens = Self.tokens(in: lower[index])
                return tokens.filter { $0.decimals == 3 }.count >= 2 && tokens.contains { $0.decimals == 2 && !$0.isPercent }
            }
        }
        var items: [ParsedItem] = []
        var itemIndexes: [Int] = []
        for index in candidateRows where !excluded.contains(index) || table != nil {
            guard var item = analyseRow(lower[index], columns: table?.columns, billPurity: billPurity,
                                        billRates: billRates, date: date) else { continue }
            if item.huid == nil, let code = huidOnRow(lines[index], table: table) { item.huid = code }
            if Patterns.matches(lower[index], #"\btotal\b"#) { continue }
            items.append(item)
            itemIndexes.append(index)
        }
        // Describe each item from its own row, or the description row just below / above it.
        let itemSet = Set(itemIndexes)
        for (offset, index) in itemIndexes.enumerated() {
            var neighbours = [index, index + 1, index - 1]
            if let table { neighbours = neighbours.filter { table.rows.contains($0) } }
            for neighbour in neighbours where lower.indices.contains(neighbour) && !excluded.contains(neighbour) {
                if neighbour != index && itemSet.contains(neighbour) { continue }
                if items[offset].itemType == nil,
                   let type = Self.jewelleryType(in: lower[neighbour], trusted: table != nil) {
                    items[offset].itemType = type
                    items[offset].description = Self.describe(lines[neighbour])
                }
                if items[offset].purity == nil { items[offset].purity = Self.karat(in: lower[neighbour]) }
                if items[offset].huid == nil, neighbour != index, let code = huidOnRow(lines[neighbour], table: table) {
                    items[offset].huid = code
                }
            }
            if items[offset].purity == nil { items[offset].purity = billPurity }
            completeMaths(&items[offset], billRates: billRates, row: lower[index])
        }
        return items
    }

    private func huidOnRow(_ line: String, table: TableRegion?) -> String? {
        let upper = line.uppercased()
        if let label = Patterns.firstMatchRange(upper, #"HUID\s*(?:NO|NUMBER|CODE|ID)?\s*\.?\s*[:\-#]?"#) {
            return Self.huidCodes(in: String(upper[label.upperBound...])).first
        }
        guard table?.columns.contains(where: { $0.kind == .huid }) == true else { return nil }
        return Self.huidCodes(in: upper).first { $0.contains(where: \.isNumber) }
    }

    /// Reads one table row. Uses the header's column order when the numbers line up with it; otherwise works it out:
    /// weights are the 3-decimal numbers (gross … net), amounts the 2-decimal ones.
    func analyseRow(_ line: String, columns: [Column]?, billPurity: Purity?, billRates: [Purity: Double], date: Date) -> ParsedItem? {
        let tokens = Self.tokens(in: line).filter { !$0.isPercent && !Self.isCodeLike($0) }
        var item = ParsedItem()
        item.purity = Self.karat(in: line) ?? Self.hallmark(in: line, requireContext: columns?.contains { $0.kind == .purity } != true)

        if let columns, mapColumns(tokens, columns: columns, line: line, date: date, into: &item) {
            return item.netWeight.map { $0 > 0 } == true ? item : nil
        }

        // Heuristic path.
        let weights = tokens.filter { ($0.decimals == 3 || $0.isWeightUnit) && $0.value < 5000 }
        guard weights.contains(where: { $0.value > 0 }) else { return nil }
        if weights.count >= 3 {
            item.grossWeight = weights.first?.grams
            item.netWeight = weights.last?.grams
            item.stoneWeight = weights.dropFirst().dropLast().map(\.grams).max() ?? 0
        } else if weights.count == 2 {
            item.grossWeight = max(weights[0].grams, weights[1].grams)
            item.netWeight = min(weights[0].grams, weights[1].grams)
        } else {
            item.netWeight = weights[0].grams
        }
        guard (item.netWeight ?? 0) > 0 else { return nil }

        let amounts = tokens.filter { $0.decimals == 2 && $0.unit == nil }.map(\.value)
        if amounts.count >= 3, let rowTotal = amounts.max(), rowTotal >= 100 {
            // CGST + SGST: the same amount twice, about 1.5% of the row total each; or one IGST ~3%.
            var gst: Double?
            for value in Set(amounts) where value > 0 && amounts.filter({ $0 == value }).count >= 2 {
                let share = value * 2 / rowTotal
                if share > 0.02 && share < 0.04 { gst = MoneyRounding.paise(value * 2) }
            }
            if gst == nil { gst = amounts.first { $0 / rowTotal > 0.025 && $0 / rowTotal < 0.035 } }
            if let gst, let preTax = amounts.first(where: { abs($0 + gst - rowTotal) <= 1 }) {
                item.gstAmount = gst
                item.amount = preTax
            }
        }
        if item.amount == nil, let largest = amounts.max(), largest >= 100 { item.amount = largest }
        return item
    }

    /// Maps numbers to header columns, aligned from the right (serial / purity / qty columns on the left may hold
    /// text). Returns false when the result doesn't look like a real row.
    func mapColumns(_ tokens: [NumberToken], columns: [Column], line: String, date: Date, into item: inout ParsedItem) -> Bool {
        let numeric = columns.filter { $0.kind.isNumeric }
        guard numeric.count >= 2, tokens.count >= numeric.count else { return false }
        let aligned = Array(tokens.suffix(numeric.count))
        var gst = 0.0
        var sawGST = false
        for (column, token) in zip(numeric, aligned) {
            switch column.kind {
            case .gross, .stone, .net:
                guard token.value < 5000, token.decimals == 3 || token.isWeightUnit || token.decimals == 0 && token.value == 0 else { return false }
                if column.kind == .gross { item.grossWeight = token.grams }
                if column.kind == .stone { item.stoneWeight = token.grams }
                if column.kind == .net { item.netWeight = token.grams }
            case .rate:
                guard let rate = Self.perGramRate(token.value, line: line, date: date) else { return false }
                item.ratePerGram = rate
                item.ratePerGramSource = .printedOnItem
            case .making: item.makingCharges = token.value
            case .wastage: item.wastageAmount = token.value
            case .stoneCharge: item.stoneCharges = token.value
            case .gst: gst += token.value; sawGST = true
            case .discount: break
            case .amount: item.amount = token.value
            default: break
            }
        }
        if let gross = item.grossWeight, let net = item.netWeight, net > gross + 0.001 { return false }
        if sawGST {
            item.gstAmount = MoneyRounding.paise(gst)
            if let amount = item.amount, amount > gst {
                // The last "value" column on a row with tax columns is the row total incl. tax.
                item.amount = MoneyRounding.paise(amount - gst)
            }
        }
        return true
    }

    /// Fills gold value / making from the bill's own maths: pre-tax amount − making = net weight × rate.
    func completeMaths(_ item: inout ParsedItem, billRates: [Purity: Double], row: String) {
        guard let net = item.netWeight, net > 0 else { return }
        let rate = item.ratePerGram ?? item.purity.flatMap { billRates[$0] }
        guard let rate, rate > 0 else { return }
        let gold = MoneyRounding.paise(net * rate)
        if item.ratePerGramSource == .printedOnItem {
            if item.goldValue == nil { item.goldValue = gold }
            return
        }
        guard let preTax = item.amount else { return }
        let tolerance = max(2, gold * 0.002)
        let amounts = Self.tokens(in: row).filter { $0.decimals == 2 && $0.unit == nil }.map(\.value)
        if let making = amounts.first(where: { $0 > 0 && $0 < preTax && abs(preTax - $0 - gold) <= tolerance }) {
            item.makingCharges = item.makingCharges ?? making
        } else if abs(preTax - gold) <= tolerance {
            item.makingCharges = item.makingCharges ?? 0
        } else if let making = item.makingCharges, abs(preTax - making - gold) <= tolerance {
            // already known
        } else {
            return
        }
        // The row's own numbers confirm this rate.
        item.goldValue = gold
        item.ratePerGram = rate
        item.ratePerGramSource = .derivedFromAmounts
    }

    /// Labelled values win; the table fills the gaps. With several items, the primary (first) item's own numbers
    /// are used for the single-item fields, and bill-wide totals come from labels or the sum of rows.
    func merge(items: inout [ParsedItem], into bill: inout ParsedBill) {
        guard !items.isEmpty else { return }
        var primary = items[0]
        if items.count > 1 {
            bill.grossWeight = primary.grossWeight
            bill.stoneWeight = primary.stoneWeight
            bill.netWeight = primary.netWeight
            bill.purity = primary.purity ?? bill.purity
            if primary.ratePerGram != nil {
                bill.ratePerGram = primary.ratePerGram
                bill.ratePerGramSource = primary.ratePerGramSource
            }
            bill.goldValue = primary.goldValue
            bill.makingCharges = primary.makingCharges
            bill.makingPercent = nil
            bill.wastageAmount = primary.wastageAmount
            bill.stoneCharges = primary.stoneCharges
        } else {
            bill.grossWeight = bill.grossWeight ?? primary.grossWeight
            bill.stoneWeight = bill.stoneWeight ?? primary.stoneWeight
            bill.netWeight = bill.netWeight ?? primary.netWeight
            bill.purity = bill.purity ?? primary.purity
            if bill.ratePerGram == nil || (bill.ratePerGramSource != .printedOnItem && primary.ratePerGram != nil) {
                bill.ratePerGram = primary.ratePerGram ?? bill.ratePerGram
                bill.ratePerGramSource = primary.ratePerGramSource ?? bill.ratePerGramSource
            }
            bill.goldValue = bill.goldValue ?? primary.goldValue
            bill.makingCharges = bill.makingCharges ?? primary.makingCharges
            bill.wastageAmount = bill.wastageAmount ?? primary.wastageAmount
            bill.stoneCharges = bill.stoneCharges ?? primary.stoneCharges
            // Keep the item in step with the final (label-preferred) values.
            primary.grossWeight = bill.grossWeight
            primary.stoneWeight = bill.stoneWeight
            primary.netWeight = bill.netWeight
            primary.purity = bill.purity
            primary.ratePerGram = bill.ratePerGram
            primary.ratePerGramSource = bill.ratePerGramSource
            primary.goldValue = bill.goldValue
            primary.makingCharges = bill.makingCharges
            items[0] = primary
        }
        if bill.itemType == nil, let type = primary.itemType {
            bill.itemType = type
            bill.itemDescription = primary.description
        }
        if bill.huid == nil { bill.huid = primary.huid }

        let rowGST = items.map(\.gstAmount)
        let preTax = items.map(\.amount)
        if bill.gstAmount == nil, rowGST.allSatisfy({ $0 != nil }) {
            bill.gstAmount = MoneyRounding.paise(rowGST.compactMap { $0 }.reduce(0, +))
        }
        if bill.totalAmount == nil, preTax.allSatisfy({ $0 != nil }) {
            bill.totalAmount = MoneyRounding.paise(preTax.compactMap { $0 }.reduce(0, +) + (bill.gstAmount ?? 0))
        }
        if bill.gstPercent == nil, let gst = bill.gstAmount, preTax.allSatisfy({ $0 != nil }) {
            let base = preTax.compactMap { $0 }.reduce(0, +)
            if base > 0 { bill.gstPercent = (gst / base * 1000).rounded() / 10 }
        }
    }
}
