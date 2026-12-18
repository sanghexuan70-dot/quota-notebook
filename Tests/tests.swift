import Foundation
@main struct Tests {
static func main() throws {
    let now=Date(timeIntervalSince1970:1700000000)
    for (s,m) in [("2h15m",135),("3天6时",4680),("00:45",45),("2小时 3分钟",123),("1d1h1m",1501),("7d",10080),("3:00",180)] {
        var d=Draft(nil);d.value="0";d.interval=s
        let r=try d.updated(now,"测试")!
        assert(r.percent==0 && r.reset==now.addingTimeInterval(Double(m*60)))
        assert(!r.due(now) && r.left(r.reset!)=="预计已恢复")
        let unchanged=try Draft(r,now:now).updated(now.addingTimeInterval(10),"测试")
        assert(unchanged==r)
        let confirmed=try Draft(r,now:now).updated(r.reset!,"测试",confirm:true)
        assert(confirmed?.reset==nil)
    }
    for (v,t) in [("101",""),("-1",""),("55","2:65"),("30","5h2"),("","1d"),("50","0m"),("0","50d")] {
        var d=Draft(nil);d.value=v;d.interval=t
        assert((try? d.updated(now,""))==nil)
    }
    let b=Book(file:URL(fileURLWithPath:".build/tests/test.json"));var items=Book.empty
    var d=Draft(nil);d.value="100%";items[2].five=try d.updated(now,"")
    try b.save(NotebookData(legacy:items));let loaded=try b.load().accounts;assert(loaded==items && loaded[2].five?.percent==100)
    let first=now.addingTimeInterval(60), later=now.addingTimeInterval(600)
    let short=Reading(percent:4,reset:first,at:now), week=Reading(percent:29,reset:later,at:now)
    items[0].five=short; items[0].week=week
    items[1].five=Reading(percent:3,reset:nil,at:now)
    items[1].week=Reading(percent:0,reset:first,at:now)
    try b.save(NotebookData(legacy:items))
    let reopened=try Book(file:b.file).load().accounts
    assert(reopened[0].five!.displayedPercent(first.addingTimeInterval(-0.01))==4)
    assert(reopened[0].five!.displayedPercent(first)==100 && reopened[0].week!.displayedPercent(first)==29)
    assert(reopened[1].week!.displayedPercent(first)==100 && reopened[1].five!.displayedPercent(first)==3)
    let after=later.addingTimeInterval(604800)
    assert(reopened[0].week!.displayedPercent(after)==100 && reopened[0].five!.displayedPercent(after)==100)
    assert(reopened[0].week!.percent==29 && reopened[0].week!.at==now && reopened[3].week==nil)
    var draft=Draft(short,now:after)
    let untouched=try draft.updated(after,"5h")
    assert(draft.value=="100" && untouched==short)
    draft.value="4"
    let revised=try draft.updated(after,"5h")
    assert(revised?.displayedPercent(after)==4 && revised?.reset==nil && revised?.at==after)
    print("PASS exact boundary, independent periods, offline reload, historical values, draft preservation")
    print("PASS intervals, invalid input, reset/expiry, unchanged timestamp, 4-account persistence")
}
}
