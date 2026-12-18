import Foundation
struct QuotaPair: Sendable {
    let five:Reading
    let week:Reading
}
enum QuotaParser {
    static let uncertain=Issue.input("未保存。请只截一组完整的 5h 和 Week，包含剩余百分比和重置倒计时。")
    static let ambiguous=Issue.input("未保存。截图里有多组数值，请只截常用模型的一组额度。")
    static func parse(_ words:[WordBox],now:Date) throws -> QuotaPair {
        let lines=Screenshot.lines(words).map { row in
            row.map{$0.text}.joined(separator:" ").precomposedStringWithCompatibilityMapping.lowercased()
        }
        let text=lines.joined(separator:" ")
        let percents=text.filter{$0=="%"}.count
        guard percents <= 2 else {throw ambiguous}
        guard percents==2, words.allSatisfy({!$0.text.contains("%") || $0.confidence >= 0.28}) else {throw uncertain}
        let short = /(?:^|[^a-z0-9.])(?:5\s*[-–]?\s*(?:hours?|hrs?|h(?![a-z])|小时)|五小时)/
        let weekly = /(?:^|[^a-z0-9])(?:weekly|week|7\s*[-–]?\s*days?|每周|本周|周限额|周额度|一周)/
        guard let a=text.firstMatch(of:short), let b=text.firstMatch(of:weekly),
              text.matches(of:weekly).count==1 else {throw uncertain}
        let first=min(a.range.lowerBound,b.range.lowerBound)
        let second=max(a.range.lowerBound,b.range.lowerBound)
        guard !text[..<first].contains("%") else {throw uncertain}
        let parts=[String(text[first..<second]),String(text[second...])]
        let fiveFirst=a.range.lowerBound==first
        let five=try reading(parts[fiveFirst ? 0:1].replacing(short,with:"",maxReplacements:1),limit:300,now:now)
        let week=try reading(parts[fiveFirst ? 1:0].replacing(weekly,with:"",maxReplacements:1),limit:10080,now:now)
        return QuotaPair(five:five,week:week)
    }
    static func reading(_ text:String,limit:Int,now:Date) throws -> Reading {
        guard text.filter({$0=="%"}).count==1,
              let percent=text.firstMatch(of: /(?:^|[^0-9.,+\-])([0-9]{1,3})\s*%/),
              let raw=Int(percent.1), raw<=100 else {throw uncertain}
        let left=text.contains(/remaining|left\b|available|剩余|可用|还剩/)
        let used=text.contains(/\bused\b|%used\b|consumed|已用|已使用|已消耗/)
        guard !(left && used) else {throw uncertain}
        let value=used ? 100-raw:raw
        let rest=text.replacingCharacters(in:percent.range,with:" ")
        guard !rest.contains(/(?:reset[s]?\s+at|tomorrow|today|\bam\b|\bpm\b|明天|今天|上午|下午|[0-9]:[0-9]|[0-9][.,][0-9])/)
            else {throw uncertain}
        let units = /([0-9]{1,4})\s*(days?|d|天|hours?|hrs?|h|小时|时|minutes?|mins?|m|分钟|分)(?![a-z])/
        let fields=rest.matches(of:units)
        var minutes=0
        var previous=Int.max
        for field in fields {
            let key=String(field.2)
            let factor=key.first=="d" || key=="天" ? 1440 : (key.first=="h" || key=="小时" || key=="时" ? 60:1)
            guard let n=Int(field.1), factor < previous,
                  previous==Int.max || n < (factor==60 ? 24:60) else {throw uncertain}
            minutes += n*factor
            previous=factor
        }
        let leftovers=rest.replacing(units,with:"")
        guard !leftovers.contains(where:{$0.isNumber}), minutes > 0, minutes <= limit else {throw uncertain}
        return Reading(percent:value,reset:now.addingTimeInterval(Double(minutes*60)),at:now)
    }
}
