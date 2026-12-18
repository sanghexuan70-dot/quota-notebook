import AppKit
for n in [16,32,128,256,512] {
 for f in 1...2 {
    let s=n*f
    let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:s,pixelsHigh:s,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    let ctx=NSGraphicsContext(bitmapImageRep:rep)!
    NSGraphicsContext.current=ctx
    let scale=CGFloat(s)/1024
    ctx.cgContext.scaleBy(x:scale,y:scale)
    let box=NSBezierPath(roundedRect:NSMakeRect(96,96,832,832),xRadius:188,yRadius:188)
    NSGradient(starting:NSColor(srgbRed:0.34,green:0.33,blue:0.93,alpha:1),ending:NSColor(srgbRed:0.1,green:0.12,blue:0.39,alpha:1))!.draw(in:box,angle:-70)
    for i in 0..<4 {
      let pos=CGFloat(236+i*145)
      NSColor.white.withAlphaComponent(0.2).setFill()
      NSBezierPath(roundedRect:NSMakeRect(pos,260,115,504),xRadius:57,yRadius:57).fill()
      (i%2==0 ? NSColor.white : NSColor(srgbRed:0.33,green:0.96,blue:0.83,alpha:1)).setFill()
      NSBezierPath(roundedRect:NSMakeRect(pos,260,115,CGFloat([285,430,200,360][i])),xRadius:57,yRadius:57).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/Quota.iconset/icon_\(n)x\(n)"+(f==2 ? "@2x":"")+".png"))
 }
}
