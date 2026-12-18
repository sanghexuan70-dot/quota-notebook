import Foundation

enum Issue: LocalizedError {
    case input(String)
    var errorDescription:String? { switch self { case .input(let s):return s } }
}
struct Reading: Codable, Equatable {
    var percent: Int
    var reset: Date?
    var at: Date
    func due(_ now:Date) -> Bool { reset.map{$0 <= now} ?? false }
    // Keep measurements intact. Recompute the estimate from the stored deadline on every display.
    func displayedPercent(_ now:Date) -> Int { due(now) ? 100 : percent }
    func left(_ now:Date) -> String {
        guard let end=reset else { return "未设重置" }
        if end <= now { return "预计已恢复" }
        let minutes=Int(ceil(end.timeIntervalSince(now)/60))
        if minutes >= 1440 { return "\(minutes/1440)天\(minutes%1440/60)时" }
        if minutes >= 60 { return "\(minutes/60)时\(minutes%60)分" }
        return "\(minutes)分"
    }
}
struct Account: Codable, Equatable {
    var name: String
    var five: Reading?
    var week: Reading?
    var recent: Date? { [five?.at,week?.at].compactMap{$0}.max() }
}
struct Draft {
    var value="", interval=""
    var original: Reading?
    private var initialValue=""
    init(_ r:Reading?,now:Date = .now){
        original=r
        if let r {initialValue=String(r.displayedPercent(now));value=initialValue}
    }
    func updated(_ now:Date, _ label:String, confirm:Bool=false) throws -> Reading? {
        var v=value.trimmingCharacters(in:.whitespaces)
        if v.hasSuffix("%") || v.hasSuffix("％") { v.removeLast() }
        let t=interval.trimmingCharacters(in:.whitespaces).lowercased()
        if v.isEmpty && t.isEmpty { return nil }
        guard let p=Int(v), (0...100).contains(p), v.allSatisfy({ $0.isNumber }) else {throw Issue.input("\(label) 剩余请填 0 到 100 的整数。")}
        var end=original?.reset
        if t=="-" || t=="清除" {end=nil}
        else if !t.isEmpty {
            let s=t.replacingOccurrences(of:"天",with:"d").replacingOccurrences(of:"小时",with:"h").replacingOccurrences(of:"时",with:"h").replacingOccurrences(of:"分钟",with:"m").replacingOccurrences(of:"分",with:"m").replacingOccurrences(of:" ",with:"").replacingOccurrences(of:"：",with:":")
            var minutes=0
            if let match=s.wholeMatch(of: /([0-9]{1,3}):([0-5][0-9])/) {
                minutes=Int(match.1)!*60+Int(match.2)!
            } else if let match=s.wholeMatch(of: /(?:([0-9]{1,2})d)?(?:([0-9]{1,3})h)?(?:([0-9]{1,5})m)?/) {
                minutes=(match.1.flatMap{Int($0)} ?? 0)*1440
                minutes += (match.2.flatMap{Int($0)} ?? 0)*60
                minutes += match.3.flatMap{Int($0)} ?? 0
            }
            guard (1...44640).contains(minutes) else {throw Issue.input("\(label) 倒计时请填 2h15m、3天6时 或 0:45。")}
            end=now.addingTimeInterval(Double(minutes*60))
        }
        if t.isEmpty && initialValue==v && !confirm {return original}
        if let reset=end,reset<=now {end=nil}
        return Reading(percent:p,reset:end,at:now)
    }
}
struct Periods: Codable, Equatable {
    var five: Reading?
    var week: Reading?
}

struct ModelGroup: Codable, Equatable {
    var name: String
    var records = Array(repeating: Periods(), count: 4)
}

struct NotebookData: Codable, Equatable {
    var version = 2
    var names: [String]
    var groups: [ModelGroup]
    var selected = 0

    init(legacy: [Account] = Book.empty) {
        names = legacy.map(\.name)
        groups = ["Gemini", "Claude", "GPT"].map { ModelGroup(name: $0) }
        groups[0].records = legacy.map { Periods(five: $0.five, week: $0.week) }
    }

    var accounts: [Account] {
        get {
            zip(names, groups[selected].records).map { name, values in
                Account(name: name, five: values.five, week: values.week)
            }
        }
        set {
            names = newValue.map(\.name)
            groups[selected].records = newValue.map { Periods(five: $0.five, week: $0.week) }
        }
    }

    var current: String { groups[selected].name }

    mutating func setGroup(_ raw: String, adding: Bool) throws {
        let title = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...32).contains(title.count), !title.contains(where: { $0.isNewline }) else {
            throw Issue.input("模型组名称请填 1 至 32 个字符。")
        }
        guard !groups.enumerated().contains(where: {
            (adding || $0.offset != selected) && $0.element.name.caseInsensitiveCompare(title) == .orderedSame
        }) else { throw Issue.input("这个模型组已存在，请换一个名称。") }
        if adding {
            groups.append(ModelGroup(name: title))
            selected = groups.count - 1
        } else {
            groups[selected].name = title
        }
    }

    mutating func removeSelected() throws {
        guard groups.count > 1 else {throw Issue.input("至少保留一个模型组。")}
        groups.remove(at: selected)
        selected = min(groups.count - 1, selected)
    }

    func validate() throws {
        guard version == 2, names.count == 4, groups.indices.contains(selected),
              Set(groups.map { $0.name.lowercased() }).count == groups.count,
              groups.allSatisfy({ group in
                  !group.name.isEmpty && group.records.count == 4 && group.records.allSatisfy { row in
                      [row.five, row.week].compactMap { $0 }.allSatisfy { (0...100).contains($0.percent) }
                  }
              }) else { throw Issue.input("记录文件格式不正确。") }
    }
}

struct Book {
    static var empty: [Account] { ["A","B","C","D"].map{ Account(name:"账号 "+$0) } }
    let file:URL
    var currentFile:URL { file.deletingPathExtension().appendingPathExtension("v2.json") }

    func load() throws -> NotebookData {
        if FileManager.default.fileExists(atPath:currentFile.path) {
            let data=try JSONDecoder().decode(NotebookData.self, from:Data(contentsOf:currentFile))
            try data.validate()
            return data
        }
        guard FileManager.default.fileExists(atPath:file.path) else {return NotebookData()}
        let legacy=try JSONDecoder().decode([Account].self,from:Data(contentsOf:file))
        let data=NotebookData(legacy:legacy)
        try save(data)
        return data
    }
    func save(_ records:NotebookData) throws {
        try records.validate()
        try FileManager.default.createDirectory(at:currentFile.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        try JSONEncoder().encode(records).write(to:currentFile,options:.atomic)
    }
}
