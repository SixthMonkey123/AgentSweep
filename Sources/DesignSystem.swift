import AppKit
import SwiftUI

// MARK: - 统一视觉组件库（青松坞 PineJetty 松绿品牌体系）

let pineDeep = Color(red: 0.082, green: 0.306, blue: 0.259)   // #154e42
let pineLeaf = Color(red: 0.788, green: 0.929, blue: 0.682)   // #c9edae
let pineIvory = Color(red: 0.965, green: 0.961, blue: 0.918)  // #f6f5ea

/// 与官网 mark.svg 一致的青松坞原生矢量 Logo 徽章。
struct PineMark: View {
  var size: CGFloat = 20

  var body: some View {
    Canvas { ctx, dim in
      let s = min(dim.width, dim.height) / 44.0
      let ox = (dim.width - 44.0 * s) / 2.0
      let oy = (dim.height - 44.0 * s) / 2.0
      func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }

      let tile = Path(
        roundedRect: CGRect(x: ox, y: oy, width: 44 * s, height: 44 * s),
        cornerRadius: 13 * s)
      ctx.fill(tile, with: .color(pineDeep))

      var tree = Path()
      tree.move(to: p(22, 6))
      tree.addLine(to: p(12, 19))
      tree.addLine(to: p(18, 19))
      tree.addLine(to: p(8, 30))
      tree.addLine(to: p(36, 30))
      tree.addLine(to: p(26, 19))
      tree.addLine(to: p(32, 19))
      tree.closeSubpath()
      ctx.fill(tree, with: .color(pineLeaf))

      var pier = Path()
      pier.move(to: p(22, 26))
      pier.addLine(to: p(22, 35))
      pier.move(to: p(14, 35))
      pier.addLine(to: p(30, 35))
      ctx.stroke(
        pier,
        with: .color(pineIvory),
        style: StrokeStyle(lineWidth: 2.8 * s, lineCap: .round, lineJoin: .round))
    }
    .frame(width: size, height: size)
  }
}

struct BarSegment: Identifiable {
  let id: String
  let label: String
  let value: Int64
  let color: Color
}

/// DaisyDisk / CleanMyMac 风格环形容量仪表。
struct StorageRingGauge: View {
  let monitoredBytes: Int64
  let freeBytes: Int64
  let lowLimitBytes: Int64
  var diameter: CGFloat = 68

  private var ratio: Double {
    let total = max(monitoredBytes + max(freeBytes, 0), 1)
    return min(max(Double(monitoredBytes) / Double(total), 0.04), 0.96)
  }

  private var healthColor: Color {
    if freeBytes >= 0 && freeBytes < lowLimitBytes { return .orange }
    return sea
  }

  var body: some View {
    ZStack {
      Canvas { ctx, size in
        let stroke: CGFloat = 7
        let inset = stroke / 2 + 2
        let rect = CGRect(
          x: inset, y: inset, width: size.width - inset * 2, height: size.height - inset * 2)
        let base = Path(ellipseIn: rect)
        ctx.stroke(base, with: .color(.secondary.opacity(0.16)), lineWidth: stroke)

        var arc = Path()
        let start = Angle.degrees(-90)
        let end = Angle.degrees(-90 + 360 * ratio)
        arc.addArc(
          center: CGPoint(x: size.width / 2, y: size.height / 2),
          radius: rect.width / 2,
          startAngle: start,
          endAngle: end,
          clockwise: false)
        ctx.stroke(
          arc,
          with: .color(healthColor),
          style: StrokeStyle(lineWidth: stroke, lineCap: .round))
      }
      VStack(spacing: 0) {
        Image(systemName: "internaldrive.fill")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(healthColor)
        Text(freeBytes < 0 ? "—" : "\(Int((ratio * 100).rounded()))%")
          .font(.system(size: 11, weight: .bold, design: .rounded))
          .monospacedDigit()
      }
    }
    .frame(width: diameter, height: diameter)
  }
}

/// CleanMyMac / DaisyDisk 风格多段占比彩条 + 图例。
struct ProportionalBar: View {
  let segments: [BarSegment]
  var barHeight: CGFloat = 10
  var showLegend: Bool = true

  private var activeSegments: [BarSegment] {
    segments.filter { $0.value > 0 }
  }

  private var total: Int64 {
    activeSegments.reduce(0) { $0 + $1.value }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      GeometryReader { geo in
        let w = geo.size.width
        let list = activeSegments
        if list.isEmpty || total <= 0 {
          RoundedRectangle(cornerRadius: barHeight / 2)
            .fill(.secondary.opacity(0.12))
            .frame(width: w, height: barHeight)
        } else {
          let gap: CGFloat = list.count > 1 ? 2 : 0
          let usable = max(w - gap * CGFloat(list.count - 1), 1)
          HStack(spacing: gap) {
            ForEach(list) { seg in
              let frac = Double(seg.value) / Double(total)
              let segW = max(CGFloat(frac) * usable, 6)
              RoundedRectangle(cornerRadius: barHeight / 2)
                .fill(seg.color)
                .frame(width: min(segW, usable), height: barHeight)
                .help("\(seg.label)：\(bytes(seg.value))")
            }
          }
          .frame(maxWidth: w, alignment: .leading)
          .clipShape(RoundedRectangle(cornerRadius: barHeight / 2))
        }
      }
      .frame(height: barHeight)

      if showLegend {
        HStack(spacing: 14) {
          ForEach(segments) { seg in
            HStack(spacing: 5) {
              Circle().fill(seg.color).frame(width: 7, height: 7)
              Text(seg.label).font(.caption2).foregroundStyle(.secondary)
              Text(bytes(seg.value))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(seg.value > 0 ? .primary : .tertiary)
                .monospacedDigit()
            }
          }
          Spacer(minLength: 0)
        }
      }
    }
  }
}

/// 紧凑行内占比条（用于侧边栏、目录明细与文件行）。
struct MiniUsageBar: View {
  let value: Int64
  let maxValue: Int64
  var color: Color = sea
  var height: CGFloat = 4

  private var fraction: Double {
    guard maxValue > 0, value > 0 else { return 0 }
    return min(max(Double(value) / Double(maxValue), 0.04), 1.0)
  }

  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .leading) {
        Capsule().fill(.secondary.opacity(0.14))
        if fraction > 0 {
          Capsule()
            .fill(color)
            .frame(width: max(geo.size.width * CGFloat(fraction), height))
        }
      }
    }
    .frame(height: height)
  }
}

/// 统一文件/目录类型视觉映射。
func fileTypeVisual(for pathOrName: String, detail: String = "") -> (icon: String, color: Color) {
  let ext = (pathOrName as NSString).pathExtension.lowercased()
  if detail.contains("过程缓存目录") || detail.contains("临时/日志") {
    return ("shippingbox.fill", .orange)
  }
  switch ext {
  case "pdf": return ("doc.richtext.fill", .red)
  case "png", "jpg", "jpeg", "webp", "heic", "gif", "svg", "bmp", "tiff": return ("photo.fill", .purple)
  case "mp4", "mov", "mkv", "webm", "m4v", "avi": return ("film.fill", .pink)
  case "mp3", "wav", "m4a", "flac", "aac", "ogg": return ("waveform", .indigo)
  case "zip", "rar", "7z", "tar", "gz", "tgz", "dmg", "pkg", "iso": return ("archivebox.fill", .orange)
  case "doc", "docx", "ppt", "pptx", "xls", "xlsx", "key", "pages", "md", "txt", "csv":
    return ("doc.text.fill", .blue)
  case "swift", "rs", "go", "py", "js", "ts", "tsx", "jsx", "json", "jsonl", "sh", "sql", "db":
    return ("chevron.left.forwardslash.chevron.right", sea)
  case "log", "tmp", "temp", "bak", "part": return ("clock.arrow.circlepath", .orange)
  default:
    if detail.contains("目录") || (!pathOrName.isEmpty && isDir(pathOrName)) {
      return ("folder.fill", sea)
    }
    return ("doc.fill", .secondary)
  }
}

struct FileTypeIcon: View {
  let path: String
  var detail: String = ""
  var size: CGFloat = 30

  var body: some View {
    let visual = fileTypeVisual(for: path, detail: detail)
    ZStack {
      RoundedRectangle(cornerRadius: size * 0.25)
        .fill(visual.color.opacity(0.15))
        .frame(width: size, height: size)
      Image(systemName: visual.icon)
        .font(.system(size: size * 0.44, weight: .semibold))
        .foregroundStyle(visual.color)
    }
  }
}

/// 统一 Agent 图标与徽章（优先加载本机 .app 真实图标）。
func agentAppPath(for source: String) -> String? {
  let map: [String: String] = [
    "Codex": "/Applications/ChatGPT.app",
    "WorkBuddy": "/Applications/WorkBuddy.app",
    "WorkBuddyAI": "/Applications/WorkBuddy AI.app",
    "WorkBuddy AI": "/Applications/WorkBuddy AI.app",
    "Antigravity": "/Applications/Antigravity.app",
    "DeepSeek": "/Applications/DeepSeek Harness.app",
    "DeepSeek Harness": "/Applications/DeepSeek Harness.app",
    "豆包": "/Applications/Doubao.app",
  ]
  guard let p = map[source], isDir(p) else { return nil }
  return p
}

struct AgentAvatar: View {
  let source: String
  var size: CGFloat = 30
  var badgeColor: Color? = nil

  var body: some View {
    ZStack(alignment: .bottomTrailing) {
      if let appPath = agentAppPath(for: source) {
        Image(nsImage: NSWorkspace.shared.icon(forFile: appPath))
          .resizable()
          .scaledToFit()
          .frame(width: size, height: size)
      } else {
        let icon: String = {
          switch source {
          case "Codex": return "cpu.fill"
          case "DeepSeek", "DeepSeek Harness": return "waveform.path.ecg"
          case "Antigravity": return "sparkles"
          default: return "app.fill"
          }
        }()
        ZStack {
          RoundedRectangle(cornerRadius: size * 0.28)
            .fill(sea.opacity(0.15))
            .frame(width: size, height: size)
          Image(systemName: icon)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(sea)
        }
      }
      if let badgeColor {
        Circle()
          .fill(badgeColor)
          .frame(width: max(size * 0.30, 8), height: max(size * 0.30, 8))
          .overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 1.5))
          .offset(x: 1, y: 1)
      }
    }
    .frame(width: size, height: size)
  }
}
