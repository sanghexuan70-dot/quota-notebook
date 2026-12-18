import AppKit
@main struct Integration {
    @MainActor static func main() async throws {
        _=NSApplication.shared
        let repo=Book(file:URL(fileURLWithPath:".build/tests/isolated-test/records.json"))
        var prior=Book.empty
        let at=Date(timeIntervalSince1970:1700000000)
        prior[1]=Account(name:"备用",five:Reading(percent:9,reset:at.addingTimeInterval(60),at:at),week:Reading(percent:19,reset:nil,at:at))
        prior[2]=Account(name:"工作",five:Reading(percent:38,reset:nil,at:at))
        try repo.save(prior)
        let store=Store(book:repo)
        assert(store.items==prior && store.items[1].five?.displayedPercent(.now)==100)
        let longName=try store.validAlias("long.account@example.com", at:2)
        assert(longName=="long.account@example.com")
        assert((try? store.validAlias("备用",at:2))==nil)
        let clock=QuotaSchedule(resets:[at.addingTimeInterval(3),at.addingTimeInterval(72)])
        let updates=Array(clock.entries(from:at,mode:.normal).prefix(5))
        assert(updates==[at,at.addingTimeInterval(3),at.addingTimeInterval(12),at.addingTimeInterval(72)])
        func scan(_ i:Int,_ fixture:Int) async throws {
            let shot=try Data(contentsOf:URL(fileURLWithPath:".build/tests/fixture\(fixture).png"))
            store.scan(i,from:{shot})
            while store.scanning != nil {try await Task.sleep(nanoseconds:10_000_000)}
        }
        try await scan(1,0)
        let saved=try repo.load()
        assert(saved[1].name=="备用" && saved[1].five?.percent==82 && saved[1].week?.percent==63 && saved[2]==prior[2])
        assert(saved[1].five?.displayedPercent(.now)==82 && saved[1].five?.due(.now)==false)
        print("PASS timed refresh and new screenshot replaces estimate")
        assert(store.undo==prior && !store.notice.isEmpty)
        try await scan(2,3)
        let after=try repo.load()
        assert(saved==after && !store.error.isEmpty && store.undo==prior)
        store.store(store.undo!,revert:true)
        let restored=try repo.load()
        assert(prior==restored)
        let pb=NSPasteboard.withUniqueName()
        defer {pb.releaseGlobally()}
        let file=URL(fileURLWithPath:".build/tests/fixture1.png").absoluteURL
        let data=try Data(contentsOf:file)
        for source in 0..<3 {
            pb.clearContents()
            store.editing=2
            if source==0 {pb.setData(data,forType:.png)}
            if source==1 {pb.writeObjects([file as NSURL])}
            store.scan(2,alias:"自用"){try source==2 ? Screenshot.localFile(file):Screenshot.image(from:pb)}
            while store.scanning != nil {try await Task.sleep(nanoseconds:10_000_000)}
            let read=try repo.load()
            if !store.error.isEmpty {print(source,store.error);exit(1)}
            assert(read[2].name=="自用" && read[2].five?.percent==68 && read[2].week?.percent==35 && read[1]==prior[1] && store.editing==nil)
            store.store(store.undo!,revert:true)
        }
        pb.clearContents();pb.setString("no image",forType:.string)
        store.editing=1
        store.scan(1){try Screenshot.image(from:pb)}
        assert(!store.error.isEmpty && store.editing==1 && store.items==prior)
        store.scan(1){try Screenshot.localFile(URL(fileURLWithPath:".build/tests/fixture3.png"))}
        while store.scanning != nil {try await Task.sleep(nanoseconds:10_000_000)}
        assert(!store.error.isEmpty && store.editing==1 && store.items==prior)
        guard let selection=store.selection else {fatalError("missing crop view")}
        store.scan(1,observed:selection.date){try selection.crop(CGRect(x:0,y:0,width:1,height:0.61))}
        while store.scanning != nil {try await Task.sleep(nanoseconds:10_000_000)}
        if store.items[1].five?.percent != 15 || store.items[1].week?.percent != 78 || store.selection != nil {
            print("crop failed",store.error);exit(1)
        }
        print("PASS crop multiple groups")
        print("PASS select, image paste, file drop, editor save, rollback and invalid inputs")
        print("PASS load, single row save, failure preserves data, undo, reload")
    }
}
