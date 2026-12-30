import CoreGraphics
import Foundation
import ImageIO
let rgb = CGColorSpaceCreateDeviceRGB()
func c(_ r:CGFloat,_ g:CGFloat,_ b:CGFloat) -> CGColor { CGColor(red:r/255,green:g/255,blue:b/255,alpha:1) }
for base in [16,32,128,256,512] {
    for scale in [1,2] {
        let size = base*scale
        let g = CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:0,space:rgb,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        g.scaleBy(x:CGFloat(size)/1024,y:CGFloat(size)/1024)
        g.addPath(CGPath(roundedRect:CGRect(x:80,y:80,width:864,height:864),cornerWidth:200,cornerHeight:200,transform:nil))
        g.clip()
        g.drawLinearGradient(CGGradient(colorsSpace:rgb,colors:[c(15,68,81),c(8,24,44)] as CFArray,locations:nil)!,start:CGPoint(x:250,y:920),end:CGPoint(x:780,y:110),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
        g.setLineCap(.round); g.setLineJoin(.round); g.setStrokeColor(c(99,237,199)); g.setLineWidth(52)
        g.move(to:CGPoint(x:512,y:805)); g.addLine(to:CGPoint(x:758,y:708))
        g.addCurve(to:CGPoint(x:512,y:215),control1:CGPoint(x:770,y:470),control2:CGPoint(x:702,y:318))
        g.addCurve(to:CGPoint(x:266,y:708),control1:CGPoint(x:322,y:318),control2:CGPoint(x:254,y:470))
        g.closePath(); g.strokePath()
        g.setStrokeColor(c(249,254,255)); g.setLineWidth(43)
        g.addLines(between:[CGPoint(x:186,y:518),CGPoint(x:415,y:518),CGPoint(x:476,y:628),CGPoint(x:553,y:416),CGPoint(x:615,y:518),CGPoint(x:838,y:518)])
        g.strokePath()
        let name = "icon_\(base)x\(base)" + (scale == 2 ? "@2x" : "") + ".png"
        let url = URL(fileURLWithPath:CommandLine.arguments[1]).appendingPathComponent(name)
        let dest = CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(dest,g.makeImage()!,nil)
        precondition(CGImageDestinationFinalize(dest))
    }
}
func length(_ n:Int) -> Data {
    var value = UInt32(n).bigEndian
    return withUnsafeBytes(of:&value) { Data($0) }
}
var chunks = Data()
for (code,name) in [("icp4","16x16"),("ic11","16x16@2x"),("icp5","32x32"),("ic12","32x32@2x"),("ic07","128x128"),("ic13","128x128@2x"),("ic08","256x256"),("ic14","256x256@2x"),("ic09","512x512"),("ic10","512x512@2x")] {
    let image = try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1]+"/icon_"+name+".png"))
    chunks += Data(code.utf8) + length(image.count+8) + image
}
try (Data("icns".utf8) + length(chunks.count+8) + chunks).write(to:URL(fileURLWithPath:CommandLine.arguments[2]))
