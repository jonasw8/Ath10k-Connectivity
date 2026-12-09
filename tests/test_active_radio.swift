import Foundation
import CoreGraphics

@main
enum ActiveRadioTests {
    static func main() {
        let twenty = ActiveRadio(channel: 6, widthMHz: 20, phy: "HT20-1SS")
        let forty = ActiveRadio(channel: 9, widthMHz: 40, phy: "HT40-2SS")
        precondition(twenty.mode == "HT20" && twenty.summary.contains("20 MHz"))
        precondition(forty.mode == "HT40" && forty.summary.contains("40 MHz"))
        precondition(twenty.band != ActiveRadio(channel: 36).band)
        for width in [20,40,80] {
            let mode = "VHT\(width)"
            let radio = ActiveRadio(channel: 161, widthMHz: width, phy: mode + "-2SS")
            precondition(radio.mode == mode && radio.band == "5 GHz")
            precondition(radio.summary.contains("\(width) MHz"))
        }
        // Band/width alone cannot tell legacy, HT20 and VHT20 apart.
        let missingPHY = ActiveRadio(channel: 149, widthMHz: 80)
        precondition(missingPHY.mode == nil && missingPHY.summary.contains("80 MHz"))
        precondition(!missingPHY.summary.contains("VHT"))
        precondition(ActiveRadio(channel: 1, widthMHz: 20, phy: "legacy").mode != nil)
        precondition(ActiveRadio(channel: 1, widthMHz: 40, phy: "legacy").mode == nil)
        precondition(ActiveRadio(channel: 1, widthMHz: 20, phy: "VHT20-1SS").mode == nil)
        // Old cached PHY with a new width must not be presented as negotiated.
        precondition(ActiveRadio(channel: 36, widthMHz: 40, phy: "HT20-1SS").mode == nil)
        precondition(ActiveRadio(channel: 149, widthMHz: 20, phy: "VHT80-2SS").mode == nil)
        for raw in ["HT80-1SS","VHT160-2SS","HT20--1SS","HT20-8SS","VHT80-2SS-extra","<script>"] {
            precondition(ActiveRadio(channel: 149, widthMHz: 80, phy: raw).mode == nil)
        }
        precondition(ActiveRadio(channel: 0).band == nil)
        precondition(ActiveRadio(channel: 15).band == nil)
        precondition(ActiveRadio(channel: 999).band == nil)
        precondition(!ActiveRadio(channel: 36, widthMHz: 0).summary.contains("0 MHz"))
        let data = try! JSONEncoder().encode(forty)
        precondition(try! JSONDecoder().decode(ActiveRadio.self, from: data) == forty)
        precondition(PanelSizePolicy.height(0) > 0)
        precondition(PanelSizePolicy.height(-10) > 0)
        precondition(PanelSizePolicy.height(.nan).isFinite)
        precondition(PanelSizePolicy.height(.infinity).isFinite)
        precondition(PanelSizePolicy.height(99999) <= 600)
        precondition(PanelSizePolicy.height(350.4) == 351)
        precondition(PanelSizePolicy.height(124) == 124)
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 875)
        let anchor = CGRect(x: 1180, y: 875, width: 45, height: 25)
        let full = PanelSizePolicy.frame(anchor: anchor, visibleFrame: screen, proposedHeight: 480)
        let paused = PanelSizePolicy.frame(anchor: anchor, visibleFrame: screen, proposedHeight: 124)
        precondition(full.maxY == paused.maxY && full.minX == paused.minX)
        precondition(paused.height == 124 && paused.maxY == anchor.minY - 4)
        for display in [screen, CGRect(x: -1920, y: 120, width: 1920, height: 1000),
                        CGRect(x: 1440, y: -900, width: 1200, height: 876)] {
            for x in [display.minX, display.midX, display.maxX] {
                let button = CGRect(x: x, y: display.maxY, width: 45, height: 24)
                for height in [124.0, 480.0, 99999.0, .nan, .infinity] {
                    let frame = PanelSizePolicy.frame(anchor: button, visibleFrame: display, proposedHeight: height)
                    precondition(display.contains(frame))
                    precondition(frame.width == 320 && frame.height.isFinite && frame.height > 0)
                }
            }
        }
        let short = CGRect(x: 0, y: 0, width: 280, height: 200)
        precondition(short.contains(PanelSizePolicy.frame(anchor: anchor, visibleFrame: short, proposedHeight: 600)))
        print("Active radio passed: real HT/VHT widths, legacy/missing data, stale-mode mismatch, invalid fields and snapshot round trip.")
        print("Panel geometry passed: compact height, stable top on shrink/growth, both screen edges, offset/negative displays and bounded frames.")
    }
}
