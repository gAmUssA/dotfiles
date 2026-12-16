// Read the images once. Only the displayed, re-encoded pixels cross the boundary.
ObjC.import('AppKit')
function preview() {
    const data = $.NSFileHandle.fileHandleWithStandardInput.readDataToEndOfFile
    const input = JSON.parse(ObjC.unwrap($.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding)))
    const app = $.NSApplication.sharedApplication
    const alert = $.NSAlert.alloc.init
    alert.messageText = 'Send both screenshots to TypeSafe Jev?'
    alert.informativeText = 'Review the redacted images. Both orders will be sent as two paid requests. Cancel if you cannot confirm the contents.'
    alert.addButtonWithTitle('Cancel')
    alert.addButtonWithTitle('Send pair')
    const panel = $.NSView.alloc.initWithFrame($.NSMakeRect(0, 0, 760, 350))
    const images = input.map((text, i) => {
        const bytes = $.NSData.alloc.initWithBase64EncodedStringOptions(text, 0)
        const bitmap = $.NSBitmapImageRep.imageRepWithData(bytes)
        if (!bitmap || !bitmap.pixelsWide || !bitmap.pixelsHigh) throw Error('Invalid bitmap')
        const png = bitmap.representationUsingTypeProperties($.NSBitmapImageFileTypePNG, $({}))
        const view = $.NSImageView.alloc.initWithFrame($.NSMakeRect(i * 384, 0, 376, 350))
        view.imageScaling = $.NSImageScaleProportionallyDown
        view.image = $.NSImage.alloc.initWithData(png)
        panel.addSubview(view)
        return ObjC.unwrap(png.base64EncodedStringWithOptions(0))
    })
    alert.accessoryView = panel
    app.activateIgnoringOtherApps(true)
    if (alert.runModal === 1001) return JSON.stringify(images)
    return ''
}
preview()
