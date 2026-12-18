import SwiftUI
import UniformTypeIdentifiers

extension Screenshot {
    static let allowed:[UTType] = [.png,.jpeg,.tiff,.heic,.heif,.webP,.bmp]
    static let imageTypes = allowed.map{NSPasteboard.PasteboardType($0.identifier)}
    static let importTypes = imageTypes + [.fileURL]

    static func localFile(_ url:URL) throws -> Data {
        guard url.isFileURL, (url.host ?? "").isEmpty || url.host=="localhost",
              let type=UTType(filenameExtension:url.pathExtension), allowed.contains(where:{type.conforms(to:$0)}) else {
            throw Issue.input("请选择 PNG、JPEG、HEIC、WebP、BMP 或 TIFF 图片。")
        }
        let scoped=url.startAccessingSecurityScopedResource()
        defer {if scoped {url.stopAccessingSecurityScopedResource()}}
        do {
            let attrs=try url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey,.isSymbolicLinkKey,.volumeIsLocalKey])
            guard attrs.isRegularFile==true,attrs.isSymbolicLink != true,attrs.volumeIsLocal != false,
                  let size=attrs.fileSize,size>0,size<=90_000_000 else {
                throw Issue.input("请使用本地图片文件，大小不超过 90 MB。")
            }
            return try Data(contentsOf:url)
        } catch let issue as Issue {throw issue}
        catch {throw Issue.input("无法读取图片，请用「选择图片」重新打开。")}
    }

    @MainActor static func image(from board:NSPasteboard) throws -> Data {
        guard (board.pasteboardItems?.count ?? 0) <= 1 else {
            throw Issue.input("一次只能识别一张图片，请重新选择。")
        }
        if board.availableType(from:[.fileURL]) != nil,
           let file=(board.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL])?.first {
            return try localFile(file)
        }
        guard let type=board.availableType(from:imageTypes), let data=board.data(forType:type), !data.isEmpty else {
            throw Issue.input("剪贴板中没有图片。请复制一张截图，或在账号里选择图片。")
        }
        return data
    }
}

// This view only handles explicit drag, click, or paste actions inside this editor.
struct ImageTarget:NSViewRepresentable {
    @Binding var highlighted:Bool
    let submit:(NSPasteboard)->Void
    let choose:()->Void
    func makeNSView(context:Context)->Receiver {Receiver(self)}
    func updateNSView(_ view:Receiver,context:Context){view.target=self}
    static func dismantleNSView(_ view:Receiver,coordinator:()){view.stopKeys()}

    final class Receiver:NSView {
        var target:ImageTarget
        var monitor:Any?
        init(_ target:ImageTarget){
            self.target=target
            super.init(frame:.zero)
            registerForDraggedTypes(Screenshot.importTypes)
        }
        required init?(coder:NSCoder){nil}
        func stopKeys(){
            if let token=monitor {NSEvent.removeMonitor(token);monitor=nil}
        }
        override func viewDidMoveToWindow(){
            super.viewDidMoveToWindow()
            stopKeys()
            guard window != nil else{return}
            monitor=NSEvent.addLocalMonitorForEvents(matching:.keyDown){[weak self] e in
                guard let self,let win=self.window,win.isKeyWindow,win===e.window,
                      e.modifierFlags.intersection([.command,.control,.shift,.option]) == .command,
                      e.charactersIgnoringModifiers?.lowercased()=="v" else{return e}
                let board=NSPasteboard.general
                if board.availableType(from:Screenshot.importTypes) != nil {
                    if !e.isARepeat {self.target.submit(board)}
                    return nil
                }
                if let field=win.firstResponder as? NSTextView {field.paste(nil);return nil}
                return e
            }
        }
        override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation {
            guard sender.draggingPasteboard.availableType(from:Screenshot.importTypes) != nil else{return []}
            target.highlighted=true
            return .copy
        }
        override func draggingExited(_ sender:NSDraggingInfo?){target.highlighted=false}
        override func draggingEnded(_ sender:NSDraggingInfo){target.highlighted=false}
        override func performDragOperation(_ sender:NSDraggingInfo)->Bool {
            target.highlighted=false
            target.submit(sender.draggingPasteboard)
            return true
        }
        override func mouseDown(with event:NSEvent){target.choose()}
        override func resetCursorRects(){addCursorRect(bounds,cursor:.pointingHand)}
    }
}

struct ImageImport:View {
    @ObservedObject var store:Store
    let index:Int
    let alias:String
    @State private var highlighted=false
    @State private var choosing=false
    private var busy:Bool {store.scanning != nil || choosing}
    func submit(_ board:NSPasteboard) {
        guard !busy,store.selection==nil,store.editing==index else{return}
        store.scan(index,alias:alias){try Screenshot.image(from:board)}
    }
    func choose() {
        guard !busy,store.selection==nil,store.editing==index else{return}
        choosing=true
        let panel=NSOpenPanel()
        panel.title="选择一张额度截图"
        panel.prompt="识别并保存"
        panel.allowedContentTypes=Screenshot.allowed
        panel.allowsMultipleSelection=false
        panel.canChooseDirectories=false
        panel.canChooseFiles=true
        panel.canDownloadUbiquitousContents=false
        panel.canResolveUbiquitousConflicts=false
        panel.resolvesAliases=false
        let result=panel.runModal()
        choosing=false
        guard result == .OK,let file=panel.url,store.editing==index else{return}
        store.scan(index,alias:alias){try Screenshot.localFile(file)}
    }
    var body:some View {
        HStack(spacing:11){
            if busy {ProgressView().controlSize(.small).frame(width:27)}
            else {Image(systemName:"photo.badge.plus").font(.system(size:22)).foregroundStyle(iris)}
            VStack(alignment:.leading,spacing:4){
                Text(store.scanning != nil ? "正在本机识别…" : highlighted ? "松开以识别并保存" : "拖入截图或按 ⌘V 粘贴").font(.headline)
                Text("截取当前组的 5h 和 Weekly，识别后自动保存。").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("选择图片",action:choose).controlSize(.regular).buttonStyle(.borderedProminent).tint(iris)
        }.padding(.horizontal,15).frame(height:76)
        .background(iris.opacity(highlighted ? 0.18:0.055),in:RoundedRectangle(cornerRadius:12))
        .overlay(RoundedRectangle(cornerRadius:12).stroke(iris.opacity(highlighted ? 1:0.45),style:StrokeStyle(lineWidth:1.3,dash:[5,4])).allowsHitTesting(false))
        .background(ImageTarget(highlighted:$highlighted,submit:submit,choose:choose))
        .disabled(busy)
    }
}

struct SelectionImage {
    let image:CGImage
    let date:Date
    init?(_ data:Data,at:Date){
        guard let src=CGImageSourceCreateWithData(data as CFData,nil),
              let thumb=CGImageSourceCreateThumbnailAtIndex(src,0,[
                kCGImageSourceCreateThumbnailFromImageAlways:true,
                kCGImageSourceCreateThumbnailWithTransform:true,
                kCGImageSourceThumbnailMaxPixelSize:4800
              ] as CFDictionary) else{return nil}
        image=thumb
        date=at
    }
    func crop(_ box:CGRect) throws->Data {
        let pixels=box.applying(CGAffineTransform(scaleX:CGFloat(image.width),y:CGFloat(image.height))).integral
        guard pixels.width>40,pixels.height>20,let part=image.cropping(to:pixels),
              let png=NSBitmapImageRep(cgImage:part).representation(using:.png,properties:[:]) else {
            throw Issue.input("选区太小，请重新框选两项完整额度。")
        }
        return png
    }
}
struct SelectQuota:View {
    @ObservedObject var store:Store
    let source:SelectionImage
    let index:Int
    let alias:String
    @State private var box:CGRect = .zero
    var body:some View {
        VStack(alignment:.leading,spacing:9){
            Text("框选同一组的 5h 和 Week").font(.title2.bold())
            Text("拖动鼠标画框，包含两项百分比和重置时间。松开后自动识别，保存到「"+store.data.current+" · "+alias+"」。").font(.callout)
            GeometryReader { geo in
                let scale=min(geo.size.width/CGFloat(source.image.width),geo.size.height/CGFloat(source.image.height))
                let w=CGFloat(source.image.width)*scale
                let h=CGFloat(source.image.height)*scale
                Image(decorative:source.image,scale:1).resizable().frame(width:w,height:h)
                    .overlay(alignment:.topLeading) {
                        if !box.isEmpty {
                            Rectangle().fill(.blue.opacity(0.16)).border(.blue,width:2)
                                .frame(width:box.width,height:box.height).offset(x:box.minX,y:box.minY)
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance:3)
                        .onChanged{v in box=CGRect(x:v.startLocation.x,y:v.startLocation.y,width:v.translation.width,height:v.translation.height).standardized.intersection(CGRect(x:0,y:0,width:w,height:h))}
                        .onEnded{_ in
                            guard !box.isEmpty,store.scanning==nil else{return}
                            let rect=box.applying(CGAffineTransform(scaleX:1/w,y:1/h))
                            store.scan(index,alias:alias,observed:source.date){try source.crop(rect)}
                        })
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }.background(.black.opacity(0.08),in:RoundedRectangle(cornerRadius:9))
            HStack{
                if store.scanning != nil {ProgressView().controlSize(.small); Text("正在识别选区…")}
                else {Text(store.error).font(.callout).foregroundStyle(.secondary).lineLimit(2)}
                Spacer()
                Button("返回编辑"){store.selection=nil;store.error=""}.keyboardShortcut(.cancelAction)
            }.frame(height:38)
        }.disabled(store.scanning != nil).background(Color(nsColor:.windowBackgroundColor))
    }
}
