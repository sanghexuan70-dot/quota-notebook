import SwiftUI
import AppKit
let iris=Color(nsColor:NSColor(name:nil) { appearance in
    appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? NSColor(srgbRed:0.56,green:0.56,blue:1,alpha:1) : NSColor.systemIndigo
})

let colors:[Color] = [iris,.teal,.orange,.purple]
func stamp(_ d:Date?) -> String {
    guard let d else {return "未记录"}
    let df=DateFormatter();df.dateFormat=Calendar.current.isDateInToday(d) ? "HH:mm" : "M/d HH:mm"
    return df.string(from:d)
}
@MainActor final class Store:ObservableObject {
    @Published var refreshDate=Date()
    @Published private(set) var data=NotebookData()
    var items:[Account] { data.accounts }
    var onEditChange: ((Bool)->Void)?
    @Published var editing:Int? {didSet{onEditChange?(editing != nil)}}
    @Published var error=""
    @Published var locked=false
    @Published var scanning:Int?
    @Published var notice=""
    @Published var selection:SelectionImage?
    func validAlias(_ name:String,at index:Int) throws -> String {
        let alias=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !alias.isEmpty && alias.count<=254 else {throw Issue.input("请输入账号名或完整邮箱，最多 254 个字符。")}
        guard !items.enumerated().contains(where:{$0.offset != index && $0.element.name==alias}) else {throw Issue.input("别名重复，请换一个便于区分的名称。")}
        return alias
    }
    func scan(_ i:Int, alias:String?=nil, observed:Date?=nil, from imageProvider: @MainActor () throws -> Data = Screenshot.readImage) {
        guard !locked, scanning == nil, editing == nil || editing == i else{return}
        error="";notice=""
        do {
            let name=try validAlias(alias ?? items[i].name,at:i)
            let image=try imageProvider()
            let time=observed ?? Date()
            let target=data.selected
            scanning=i
            Task {
                defer {scanning=nil}
                do {
                    let pair=try await Task.detached(priority:.userInitiated){
                        try QuotaParser.parse(Screenshot.words(image),now:time)
                    }.value
                    guard data.selected==target else {self.error="模型组已切换，请重新识别。";return}
                    var next=items
                    next[i].name=name
                    next[i].five=pair.five
                    next[i].week=pair.week
                    store(next)
                    if error.isEmpty {
                        notice="已保存至 "+data.current+" · "+items[i].name+" · 截图记录于 "+stamp(time)
                    }
                } catch {
                    self.error=error.localizedDescription
                    if self.selection == nil, self.error==QuotaParser.ambiguous.localizedDescription,
                       let preview=SelectionImage(image,at:time) {
                        self.selection=preview
                        if self.editing==nil { self.editing=i }
                        self.error="图片中有多组数值，原记录未变。"
                    }
                }
            }
        } catch {self.error=error.localizedDescription}
    }
    @Published private(set) var undo:NotebookData?
    @Published var managing:GroupAction? { didSet {onEditChange?(managing != nil || editing != nil)} }
    let book:Book
    init(book:Book=Book(file:FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("QuotaNotebook/records.json"))){
        self.book=book
        do {data=try book.load()} catch {locked=true;self.error="读取记录失败，已停止写入以保护原数据。"}
    }
    var canSwitch: Bool { !locked && editing == nil && scanning == nil && managing == nil }
    func select(_ index:Int) {
        guard canSwitch, data.groups.indices.contains(index), data.selected != index else{return}
        var next=data
        next.selected=index
        do {
            try book.save(next)
            data=next;error="";notice=""
        } catch {self.error="无法保存标签选择，请检查磁盘空间。"}
    }
    func changeGroup(_ action:GroupAction, title:String="") {
        guard scanning == nil, editing == nil, !locked else{return}
        var next=data
        do {
            switch action {
            case .add: try next.setGroup(title,adding:true)
            case .rename: try next.setGroup(title,adding:false)
            case .remove: try next.removeSelected()
            }
            commit(next)
        } catch {self.error=error.localizedDescription}
    }
    func restore() {
        guard let undo,canSwitch else{return}
        commit(undo,revert:true)
    }
    func store(_ next:[Account]){
        var updated=data
        updated.accounts=next
        commit(updated)
    }
    private func commit(_ next:NotebookData,revert:Bool=false){
        guard !locked else{return}
        do {
            try book.save(next)
            selection=nil
            notice=revert ? "已撤销上次保存" : ""
            undo=revert ? nil : data
            data=next
            editing=nil
            managing=nil
            error=""
        } catch {self.error="未能写入本地记录，请检查磁盘空间。"}
    }
}
// Schedule only visible countdown changes, including exact deadlines.
struct QuotaSchedule:TimelineSchedule {
    let resets:[Date]
    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
        AnySequence(sequence(first:startDate) { date in
            resets.compactMap { end -> Date? in
                let seconds=end.timeIntervalSince(date)
                guard seconds>0 else{return nil}
                let ticks=max(0,ceil(seconds/60)-1)
                let next=end.addingTimeInterval(-ticks*60)
                return next>date ? next : end
            }.min()
        })
    }
}
private enum Layout {
    static let nameWidth:CGFloat=224
    static let width:CGFloat=700
}
struct Meter:View {
    let period:String
    let r:Reading?
    let now:Date
    let tint:Color
    var body:some View {
        let expired=r?.due(now) == true
        let shown=r?.displayedPercent(now)
        let color:Color = (shown ?? 100) <= 15 ? .orange : tint
        VStack(alignment:.leading,spacing:6){
            HStack(alignment:.firstTextBaseline,spacing:2){
                Text(shown.map{"\($0)%"} ?? "—").font(.system(size:17,weight:.semibold,design:.rounded)).foregroundStyle(r==nil ? Color.secondary : .primary)
                Spacer()
                Text(r?.left(now) ?? "").font(.system(size:11)).foregroundStyle(expired ? tint : .secondary)
            }
            GeometryReader{g in
                Capsule().fill(Color.secondary.opacity(0.14)).overlay(alignment:.leading){
                    Capsule().fill(color).frame(width:g.size.width*CGFloat(shown ?? 0)/100)
                }
            }.frame(height:5)
            HStack(alignment:.firstTextBaseline,spacing:4){
                Text(period).font(.system(size:11,weight:.semibold)).foregroundStyle(tint)
                Spacer(minLength:2)
                Text(r == nil ? "未记录" : "记录于 "+stamp(r?.at))
                    .font(.system(size:10)).foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
        }.monospacedDigit().frame(width:144)
    }
}
struct Row:View {
    let index:Int
    let item:Account
    let now:Date
    @State private var hover=false
    var body:some View{
        HStack(spacing:18){
            HStack(spacing:8){
                Text(["A","B","C","D"][index]).font(.system(size:14,weight:.bold,design:.rounded)).frame(width:28,height:28).foregroundStyle(colors[index]).background(colors[index].opacity(0.13),in:Circle())
                Text(item.name).font(.system(size:13,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.8).truncationMode(.middle).help(item.name)
            }.frame(width:Layout.nameWidth,alignment:.leading)
            Meter(period:"5h",r:item.five,now:now,tint:iris)
            Meter(period:"Weekly",r:item.week,now:now,tint:.teal)
            Image(systemName:"chevron.right").font(.system(size:11,weight:.medium)).foregroundStyle(.secondary).frame(width:10)
        }.padding(.horizontal,12).frame(height:80)
        .background(hover ? Color.accentColor.opacity(0.09) : Color(nsColor:.controlBackgroundColor).opacity(0.8),in:RoundedRectangle(cornerRadius:13))
        .contentShape(Rectangle()).onHover{hover=$0}
    }
}
struct Editor:View {
    @ObservedObject var store:Store
    let index:Int
    @State var name:String
    @State var five:Draft
    @State var week:Draft
    @State var confirm=false
    @FocusState private var focus:Int?
    init(_ s:Store,_ i:Int) {
        store=s;index=i
        let a=s.items[i];_name=State(initialValue:a.name);_five=State(initialValue:Draft(a.five));_week=State(initialValue:Draft(a.week))
    }
    func save(){
        let now=Date()
        do {
            let alias=try store.validAlias(name,at:index)
            var edited=store.items
            edited[index]=try Account(name:alias,five:five.updated(now,"5h",confirm:confirm),week:week.updated(now,"Week",confirm:confirm))
            store.store(edited)
        } catch {store.error=error.localizedDescription}
    }
    func fields(_ title:String,_ d:Binding<Draft>,_ n:Int,_ tint:Color)->some View{
        VStack(alignment:.leading,spacing:7){
            HStack{
                Text(title).font(.headline).foregroundStyle(tint).frame(width:100,alignment:.leading)
                TextField("0–100",text:d.value).focused($focus,equals:n).frame(width:82).accessibilityLabel(title+"剩余百分比")
                Text("%").foregroundStyle(.secondary)
                Spacer()
                TextField("可选，如 "+(n==1 ? "2h15m":"3d6h"),text:d.interval).focused($focus,equals:n+1).frame(width:190).accessibilityLabel(title+"距重置")
            }
            if let old=d.wrappedValue.original {
                HStack{
                    Text("上次 "+stamp(old.at)+" · \(old.percent)%")
                    Spacer()
                    Text(old.due(.now) ? "预计已恢复 · "+stamp(old.reset) : (old.reset.map{"重置时间 "+stamp($0)} ?? "未设重置时间"))
                }.font(.caption).foregroundStyle(.secondary)
            }
        }.padding(12).frame(height:78).background(Color(nsColor:.controlBackgroundColor),in:RoundedRectangle(cornerRadius:12))
    }
    var body:some View{
        VStack(alignment:.leading,spacing:10){
            HStack{
                Text(store.data.current+" · 记录额度").font(.title2.bold()).lineLimit(1).help(store.data.current)
                Spacer()
                Text("账号名或邮箱").foregroundStyle(.secondary)
                TextField("账号名或完整 Google 邮箱",text:$name).frame(width:290).focused($focus,equals:0)
            }
            ImageImport(store:store,index:index,alias:name)
            HStack{
                Text("周期").frame(width:105,alignment:.leading);Text("剩余额度");Spacer();Text("距重置还有").frame(width:190,alignment:.leading)
            }.padding(.horizontal,14).foregroundStyle(.secondary).font(.callout)
            fields("5h · 五小时",$five,1,iris)
            fields("Weekly · 每周",$week,3,.teal)
            VStack(alignment:.leading,spacing:6){
                Text("倒计时可填 2h15m、3天6时 或 0:45。留空保留未到期时间，填 - 清除。")
                Text("账号名在所有模型组中共用。删除百分比并留空倒计时，只清除当前模型组的这一项。")
            }.font(.system(size:12)).foregroundStyle(.secondary)
            Toggle("两项都已核对，同时更新记录时间",isOn:$confirm)
            Spacer(minLength:0)
            HStack{
                Text(store.error).foregroundStyle(.red).font(.callout).lineLimit(2)
                Spacer()
                Button("取消"){store.editing=nil;store.error=""}.keyboardShortcut(.cancelAction)
                Button("保存"){save()}.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            }
        }.controlSize(.large).textFieldStyle(.roundedBorder).disabled(store.scanning != nil || store.selection != nil)
        .opacity(store.selection == nil ? 1:0)
        .accessibilityHidden(store.selection != nil)
        .overlay {
            if let selection=store.selection {
                SelectQuota(store:store,source:selection,index:index,alias:name)
            }
        }
    }
}
struct Dashboard:View {
    @ObservedObject var store:Store
    func accountRow(_ i:Int,now:Date)->some View {
        let item=store.items[i]
        let label="截图识别并保存至"+store.data.current+" · "+item.name
        return HStack(spacing:7) {
            Button{store.error="";store.notice="";store.editing=i} label:{
                Row(index:i,item:item,now:max(now,Date()))
            }.buttonStyle(.plain)
            Button{store.scan(i)} label:{
                VStack(spacing:5){
                    if store.scanning==i {ProgressView().controlSize(.small)}
                    else {Image(systemName:"text.viewfinder").font(.system(size:20,weight:.medium))}
                    Text(store.scanning==i ? "识别中" : "识别").font(.system(size:11,weight:.medium))
                }.frame(width:54,height:80).foregroundStyle(iris).background(iris.opacity(0.1),in:RoundedRectangle(cornerRadius:13)).contentShape(Rectangle())
            }.buttonStyle(.plain).help(label).accessibilityLabel(label)
        }.disabled(store.locked || store.scanning != nil)
    }
    var accountRows:some View {
        let resets=store.items.flatMap{[$0.five?.reset,$0.week?.reset]}.compactMap{$0}
        return TimelineView(QuotaSchedule(resets:resets)){ctx in
            VStack(spacing:8){
                ForEach(0..<4,id:\.self){i in
                    accountRow(i,now:ctx.date)
                }
            }
        }
        .id(resets + [store.refreshDate])
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didWakeNotification)){ _ in store.refreshDate=Date() }
        .onReceive(NotificationCenter.default.publisher(for:.NSSystemClockDidChange)){ _ in store.refreshDate=Date() }
    }
    var body:some View {
        Group{
            if let mode=store.managing {GroupEditor(store:store,mode:mode)}
            else if let i=store.editing {Editor(store,i).id(i)}
            else {
                VStack(alignment:.leading,spacing:10){
                    HStack{
                        Image(systemName:"chart.bar.xaxis").font(.system(size:18,weight:.semibold)).foregroundStyle(iris)
                        Text("额度本").font(.system(size:21,weight:.bold))
                        Text("离线记录").font(.caption.weight(.medium)).padding(.horizontal,7).padding(.vertical,4).foregroundStyle(.teal).background(.teal.opacity(0.11),in:Capsule())
                        Spacer()
                        if store.undo != nil {Button("撤销上次保存"){store.restore()}.buttonStyle(.link).disabled(store.scanning != nil)}
                        Button{NSApp.terminate(nil)} label:{Image(systemName:"power").frame(width:24,height:24)}.buttonStyle(.plain).help("退出额度本").accessibilityLabel("退出额度本")
                    }
                    GroupBar(store:store)
                    HStack(spacing:18){
                        Text("账号").padding(.leading,12)
                        Spacer()
                        Text("截图").frame(width:54)
                    }.font(.system(size:12,weight:.medium)).foregroundStyle(.secondary).padding(.top,4)
                    accountRows
                    Spacer(minLength:0)
                    if let i=store.scanning {
                        Text("正在本机识别截图 · "+store.items[i].name).foregroundStyle(iris)
                    } else if !store.error.isEmpty {
                        Text(store.error).font(.system(size:12)).foregroundStyle(.red).lineLimit(2)
                    } else if !store.notice.isEmpty {
                        Label(store.notice,systemImage:"checkmark.circle.fill").font(.system(size:12)).foregroundStyle(.teal).lineLimit(2)
                    } else {
                        Text("先选模型组，再点账号旁的「识别」保存截图。各组独立记录，账号名共用。").font(.system(size:12)).foregroundStyle(.secondary)
                    }
                }
            }
        }.padding(18).frame(width:Layout.width,height:550).background(Color(nsColor:.windowBackgroundColor))
    }
}
@MainActor final class Delegate:NSObject,NSApplicationDelegate {
    var status:NSStatusItem!
    let pop=NSPopover()
    let store=Store()
    func applicationDidFinishLaunching(_ notification:Notification){
        status=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        let b=status.button!
        b.image=NSImage(systemSymbolName:"chart.bar.xaxis",accessibilityDescription:"额度本");b.toolTip="额度本"
        b.target=self;b.action=#selector(togglePanel)
        pop.contentViewController=NSHostingController(rootView:Dashboard(store:store))
        pop.behavior = .transient
        store.onEditChange={ [weak self] editing in
            self?.pop.behavior=editing ? .applicationDefined : .transient
        }
        pop.animates=false
        DispatchQueue.main.async {self.togglePanel()}
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        if !pop.isShown {togglePanel()};return true
    }
    @objc func togglePanel(){
        if pop.isShown {pop.performClose(nil);return}
        NSApp.activate(ignoringOtherApps:true)
        store.refreshDate=Date()
        pop.show(relativeTo:status.button!.bounds,of:status.button!,preferredEdge:.minY)
        pop.contentViewController?.view.window?.makeKey()
    }
}
#if !TESTING
@main struct Notebook {
    @MainActor static func main(){
        let app=NSApplication.shared
        let delegate=Delegate()
        app.delegate=delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate){app.run()}
    }
}

#endif
