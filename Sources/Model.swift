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
struct Book {
    static var empty: [Account] { ["A","B","C","D"].map{ Account(name:"账号 "+$0) } }
    let file:URL
    func load() throws -> [Account] {
        guard FileManager.default.fileExists(atPath:file.path) else{return Self.empty}
        let data=try JSONDecoder().decode([Account].self,from:Data(contentsOf:file))
        guard data.count==4 && data.allSatisfy({item in [item.five,item.week].compactMap{$0}.allSatisfy{(0...100).contains($0.percent)} }) else {throw Issue.input("记录文件格式不正确。")}
        return data
    }
    func save(_ records:[Account]) throws {
        try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        try JSONEncoder().encode(records).write(to:file,options:.atomic)
    }
}
