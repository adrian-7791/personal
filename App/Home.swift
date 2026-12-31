import SwiftUI

private let istaGreen = Color(red: 46/255, green: 107/255, blue: 31/255)
private let istaMintBg = Color(red: 223/255, green: 242/255, blue: 226/255)
private let istaMintBorder = Color(red: 162/255, green: 208/255, blue: 171/255)
private let bmwOrange = Color(red: 1, green: 106/255, blue: 0)
private let pageGray = Color(red: 244/255, green: 246/255, blue: 248/255)
private let cardBorder = Color(red: 214/255, green: 219/255, blue: 225/255)
private let tankLiters = 57.0

struct Home: View {
    @ObservedObject var obd: OBD
    @State private var askRestart = false
    @State private var restartResult = ""
    @State private var coolantLog: [Double] = []
    @State private var batteryLog: [Double] = []
    @AppStorage("consumption") private var consumption = 6.0
    private let tick = Timer.publish(every: 3, on: .main, in: .common).autoconnect()
    private var on: Bool { obd.link == .on }

    var body: some View {
        GeometryReader { area in
            ScrollView {
                if area.size.width > area.size.height {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(spacing: 12) { header; car; restart }
                        VStack(spacing: 12) { cards }
                    }
                    .padding()
                } else {
                    VStack(spacing: 10) {
                        header
                        car
                        cards
                        restart
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 96) // loc peste tab bar-ul flotant
                }
            }
        }
        .background(pageGray)
        .onChange(of: on) { _, connected in
            if !connected {
                coolantLog.removeAll()
                batteryLog.removeAll()
                restartResult = ""
            }
        }
        .onReceive(tick) { _ in
            guard on else { return }
            if let v = obd.values.coolant { coolantLog = Array((coolantLog + [Double(v)]).suffix(40)) }
            if let v = obd.values.battery { batteryLog = Array((batteryLog + [v]).suffix(40)) }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            Button {
                if obd.link == .off { obd.connect() } else { obd.disconnect() }
            } label: {
                HStack(spacing: 7) {
                    Circle()
                        .fill(on ? istaGreen : (obd.link == .off ? .red : .orange))
                        .frame(width: 9, height: 9)
                    Text(on ? "Conectat (vLinker)" : (obd.link == .off ? "Conectează" : "Se conectează…"))
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Image(systemName: "bluetooth")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(red: 0/255, green: 112/255, blue: 224/255))
                }
                .padding(.horizontal, 13)
                .frame(height: 36)
                .background(.white, in: .capsule)
                .overlay(Capsule().stroke(cardBorder, lineWidth: 1))
            }
            .foregroundStyle(Color(red: 24/255, green: 28/255, blue: 34/255))

            Spacer(minLength: 6)

            Text(on ? "ISTA+ Mobile • Activ" : "ISTA+ Mobile")
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .foregroundStyle(on ? istaGreen : .secondary)
                .padding(.horizontal, 13)
                .frame(height: 36)
                .background(on ? istaMintBg : Color.gray.opacity(0.12), in: .capsule)
                .overlay(
                    Capsule().stroke(on ? istaMintBorder : Color.gray.opacity(0.25), lineWidth: 1)
                )
        }
    }

    // MARK: - Car Card

    private var car: some View {
        let img = UIImage(named: "Car") ?? homeCarFallback
        return ZStack(alignment: .topLeading) {
            Image(uiImage: img)
                .resizable()
                .aspectRatio(1028.0 / 538.0, contentMode: .fit)
                .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 2) {
                Text("BMW 320d Touring (F31)")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(Color(red: 20/255, green: 24/255, blue: 28/255))
                if on && !obd.vin.isEmpty {
                    Text("VIN: \(obd.vin)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color(red: 90/255, green: 98/255, blue: 108/255))
                }
            }
            .padding(.leading, 22)
            .padding(.top, 16)
        }
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Cards

    @ViewBuilder private var cards: some View {
        coolantCard
        markerCard(
            title: "Temperatură ulei cutie",
            readingLabel: "Ulei cutie",
            value: obd.values.trans,
            footer: "Temperatura optimă de funcționare • Stare: Normală",
            icon: "gearshape.fill",
            low: 60,
            high: 105
        )
        markerCard(
            title: "Temperatură ulei motor",
            readingLabel: "Ulei motor",
            value: obd.values.oil,
            footer: "Interval normal: 80 °C – 105 °C",
            icon: "drop.fill",
            low: 80,
            high: 105,
            inlineStatus: true
        )
        batteryCard
        fuelCard
    }

    private var coolantCard: some View {
        let value = obd.values.coolant
        let status: String = {
            guard let v = value else { return "--" }
            if v < 75 { return "Rece" }
            if v > 105 { return "Ridicată" }
            return "Optim"
        }()

        return cardShell(icon: "thermometer.medium") {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Temperatură lichid răcire")
                        .font(.footnote.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text("Lichid de răcire: \(Text(value.map { "\($0) °C" } ?? "--").bold())")
                        .font(.caption)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(status)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .layoutPriority(1)

                CoolantArcGauge(value: value)
                    .frame(width: 56, height: 36)

                GridSparkline(data: on ? coolantLog : [], strokeColor: istaGreen).id(on)
                    .frame(width: 92, height: 48)
            }
        }
    }

    private func markerCard(
        title: String,
        readingLabel: String,
        value: Int?,
        footer: String,
        icon: String,
        low: Int,
        high: Int,
        inlineStatus: Bool = false
    ) -> some View {
        let isOptimal: Bool = {
            guard let v = value else { return false }
            return (low...high).contains(v)
        }()

        return cardShell(icon: icon) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.footnote.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    if inlineStatus {
                        Text("\(readingLabel): \(Text(value.map { "\($0) °C" } ?? "--").bold()) | Stare: \(value == nil ? "--" : (isOptimal ? "Optim" : "Atenție"))")
                            .font(.caption)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    } else {
                        Text("\(readingLabel): \(Text(value.map { "\($0) °C" } ?? "--").bold())")
                            .font(.caption)
                            .lineLimit(1)
                    }

                    Text(value == nil ? "--" : footer)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
                .layoutPriority(1)

                VStack(alignment: .trailing, spacing: 6) {
                    StatusBadge(
                        text: value == nil ? "FĂRĂ DATE" : (isOptimal ? "NORMAL / OPTIM" : "ATENȚIE"),
                        isPositive: isOptimal
                    )
                    MarkerBar(value: value, minVal: 30, maxVal: 130, activeColor: istaGreen)
                        .frame(width: 102, height: 12)
                }
            }
        }
    }

    private var batteryCard: some View {
        let voltageText = obd.values.battery.map { String(format: "%.1f V", $0) } ?? "--"
        let socText = obd.batteryCharge.map { " • SoC: \($0)%" } ?? ""
        let ahText = obd.batteryAh.map { " • AGM \($0) Ah" } ?? ""

        return cardShell(icon: "minus.plus.batteryblock.fill") {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Baterie IBS (senzor inteligent)")
                        .font(.footnote.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text("Tensiune: \(Text(voltageText).bold())\(socText)\(ahText)")
                        .font(.caption)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    Text("Stare: \(obd.values.battery == nil ? "--" : "Normală")")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .layoutPriority(1)

                GridSparkline(data: on ? batteryLog : [], strokeColor: istaGreen).id(on)
                    .frame(width: 96, height: 48)
            }
        }
    }

    private var fuelCard: some View {
        let liters = obd.values.fuel.map(Double.init)
        let level = min(max((liters ?? 0) / tankLiters, 0), 1)
        let tint: Color = level < 0.10 ? .red : (level < 0.25 ? .orange : istaGreen)

        return cardShell(icon: "fuelpump.fill") {
            VStack(spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    if let l = liters {
                        Text("Carburant: \(Text("\(Int(l)) L • ≈ \(Int(l / max(consumption, 0.1) * 100)) km").bold())")
                            .font(.footnote)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                    } else {
                        Text("Carburant: --")
                            .font(.footnote.weight(.bold))
                    }
                    Spacer()
                    Text(liters == nil ? "" : "\(Int((level * 100).rounded()))%")
                        .font(.footnote.weight(.bold))
                }

                SegmentedFuelBar(level: level, tint: tint)
                    .frame(height: 10)
            }
        }
        .contextMenu {
            Picker("Consum mediu (l/100 km)", selection: $consumption) {
                ForEach([5.0, 5.5, 6.0, 6.5, 7.0, 7.5, 8.0], id: \.self) {
                    Text(String(format: "%.1f", $0)).tag($0)
                }
            }
        }
    }

    private func cardShell<Content: View>(icon: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(Color(red: 110/255, green: 118/255, blue: 128/255))
                .frame(width: 32)

            content()
        }
        .foregroundStyle(Color(red: 24/255, green: 28/255, blue: 34/255))
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 74)
        .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(cardBorder, lineWidth: 1)
        )
    }

    // MARK: - Restart

    private var restart: some View {
        VStack(spacing: 6) {
            Button { askRestart = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.clockwise")
                        .font(.headline.weight(.bold))
                    Text("Restart unitate media")
                        .font(.headline.weight(.semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(bmwOrange, in: .capsule)
            }
            .disabled(!on)
            .opacity(on ? 1 : 0.5)
            .confirmationDialog("Repornești unitatea media?", isPresented: $askRestart, titleVisibility: .visible) {
                Button("Restart", role: .destructive) { Task { restartResult = await obd.restartHU() } }
                Button("Anulează", role: .cancel) {}
            }
            if !restartResult.isEmpty {
                Text(restartResult)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 2)
    }
}

// MARK: - Subviews

private struct StatusBadge: View {
    let text: String
    let isPositive: Bool

    var body: some View {
        Text(text)
            .font(.system(size: 9.5, weight: .bold))
            .lineLimit(1)
            .foregroundStyle(isPositive ? istaGreen : bmwOrange)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(
                (isPositive ? istaMintBg : bmwOrange.opacity(0.14)),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(isPositive ? istaMintBorder : bmwOrange.opacity(0.4), lineWidth: 0.8)
            )
    }
}

private struct MarkerBar: View {
    let value: Int?
    let minVal: Double
    let maxVal: Double
    let activeColor: Color

    var body: some View {
        GeometryReader { geo in
            let ratio = value.map { min(max((Double($0) - minVal) / (maxVal - minVal), 0), 1) } ?? 0
            let barHeight: CGFloat = 6.5
            let yMid = geo.size.height / 2

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.gray.opacity(0.18))
                    .frame(height: barHeight)

                Capsule()
                    .fill(activeColor)
                    .frame(width: geo.size.width * ratio, height: barHeight)

                RoundedRectangle(cornerRadius: 1.5)
                    .fill(value == nil ? Color.clear : bmwOrange)
                    .frame(width: 3.5, height: geo.size.height)
                    .offset(x: max(0, min(geo.size.width - 3.5, geo.size.width * ratio - 1.75)))
            }
            .position(x: geo.size.width / 2, y: yMid)
        }
    }
}

private struct CoolantArcGauge: View {
    let value: Int?

    var body: some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height - 3)
            let radius = min(size.width / 2 - 4, size.height - 6)
            let lineWidth: CGFloat = 5.5

            func arcSegment(from degStart: Double, to degEnd: Double, color: Color) {
                var p = Path()
                p.addArc(center: center, radius: radius, startAngle: .degrees(degStart), endAngle: .degrees(degEnd), clockwise: false)
                ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
            }

            arcSegment(from: 180, to: 232, color: Color(red: 28/255, green: 122/255, blue: 220/255))
            arcSegment(from: 234, to: 318, color: istaGreen)
            arcSegment(from: 320, to: 360, color: bmwOrange)

            let normalized = value.map { min(max((Double($0) - 50) / 70, 0), 1) } ?? 0.57
            let angle = Angle.degrees(180 + normalized * 180).radians
            let tip = CGPoint(x: center.x + cos(angle) * (radius - 2), y: center.y + sin(angle) * (radius - 2))

            var needle = Path()
            needle.move(to: center)
            needle.addLine(to: tip)
            if value != nil { ctx.stroke(needle, with: .color(Color(red: 40/255, green: 44/255, blue: 50/255)), style: StrokeStyle(lineWidth: 2, lineCap: .round)) }
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - 2.5, y: center.y - 2.5, width: 5, height: 5)), with: .color(Color(red: 40/255, green: 44/255, blue: 50/255)))
        }
    }
}

private struct GridSparkline: View {
    let data: [Double]
    let strokeColor: Color

    var body: some View {
        Canvas { ctx, size in
            let gridColor = Color.gray.opacity(0.18)
            for c in 1..<5 {
                let x = size.width * CGFloat(c) / 5
                var l = Path(); l.move(to: CGPoint(x: x, y: 0)); l.addLine(to: CGPoint(x: x, y: size.height))
                ctx.stroke(l, with: .color(gridColor), lineWidth: 0.7)
            }
            for r in 1..<3 {
                let y = size.height * CGFloat(r) / 3
                var l = Path(); l.move(to: CGPoint(x: 0, y: y)); l.addLine(to: CGPoint(x: size.width, y: y))
                ctx.stroke(l, with: .color(gridColor), lineWidth: 0.7)
            }

            guard data.count > 1, let lo = data.min(), let hi = data.max() else { return }
            let span = max(hi - lo, 1)
            let padX: CGFloat = 5, padY: CGFloat = 7
            let drawW = max(size.width - padX * 2, 1)
            let drawH = max(size.height - padY * 2, 1)

            var line = Path()
            var lastPt = CGPoint.zero
            for (i, v) in data.enumerated() {
                let x = padX + drawW * CGFloat(i) / CGFloat(data.count - 1)
                let y = padY + drawH * (1 - CGFloat((v - lo) / span))
                let pt = CGPoint(x: x, y: y)
                if i == 0 { line.move(to: pt) } else { line.addLine(to: pt) }
                lastPt = pt
            }

            ctx.stroke(line, with: .color(strokeColor), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: lastPt.x - 3, y: lastPt.y - 3, width: 6, height: 6)), with: .color(strokeColor))
        }
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(cardBorder, lineWidth: 0.9))
    }
}

private struct SegmentedFuelBar: View {
    let level: Double
    let tint: Color

    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 5), with: .color(Color.gray.opacity(0.14)))
            let filledWidth = size.width * level
            let solidWidth = filledWidth * 0.34
            if solidWidth > 0 {
                ctx.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: solidWidth, height: size.height), cornerRadius: 5), with: .color(tint))
            }
            let step: CGFloat = 7.5, tickW: CGFloat = 4.2
            var x = solidWidth + 3.5
            while x + tickW <= size.width - 2 {
                let isFilled = x <= filledWidth
                let fade = isFilled ? max(0.35, 1.0 - 0.55 * ((x - solidWidth) / max(1, filledWidth - solidWidth))) : 0.22
                ctx.fill(Path(roundedRect: CGRect(x: x, y: 1, width: tickW, height: size.height - 2), cornerRadius: 1), with: .color(isFilled ? tint.opacity(fade) : Color.gray.opacity(fade)))
                x += step
            }
        }
    }
}

private let homeCarFallback = UIImage()