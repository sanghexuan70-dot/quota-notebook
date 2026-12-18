import Foundation
@main struct OCRTests {
    static func main() throws {
        let now=Date(timeIntervalSince1970:1700000000)
        let examples=[(82,135,63,5040),(68,135,35,4800),(78,105,36,8820)]
        for i in 0...4 {
            let data=try Data(contentsOf:URL(fileURLWithPath:".build/tests/fixture\(i).png"))
            let words=try Screenshot.words(data)
            let r=try? QuotaParser.parse(words,now:now)
            if i < examples.count {
                let (f,x,w,y)=examples[i]
                guard let r, r.five.percent==f, r.week.percent==w, r.five.reset==now.addingTimeInterval(Double(x*60)), r.week.reset==now.addingTimeInterval(Double(y*60)) else {
                    print("FAIL",i,r as Any);exit(1)
                }
            } else {assert(r==nil)}
            print("PASS screenshot",i)
        }
        let reject=["5h 20% 8h Weekly 40% 1d","5h 7.5% 1h Weekly 20% 6h","5h 40% 1h Weekly 99% 8d","5h 101% 1h Week 10% 1d","5h 18% 2h 95m Week 50% 1d","5h 2h Week 20% 6h","40% 30%","5h 20% 2h Week 30% 10:45 PM"]
        for line in reject {
            let r=try? QuotaParser.parse([WordBox(text:line,rect:.zero,confidence:1)],now:now)
            if r != nil {print("FAIL",line);exit(1)}
        }
        print("PASS rejected",reject.count)
    }
}
