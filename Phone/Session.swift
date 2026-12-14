import SwiftUI

struct Session: View {
  @Bindable var remote: Remote
  @State private var full = false
  @State private var zoom: CGFloat = 1
  @State private var pan: CGSize = .zero
  @State private var hints = false

  var body: some View {
    GeometryReader { geo in
      let region = geo.reservedRegions(kind: .division).first?.frame
      let video = remote.mode?.video == true
      let showBoth = video && remote.mode?.control == true && !full
      if let region, region.width > region.height {
        let top = max(1, region.minY - 8)
        let bottom = min(geo.size.height, region.maxY + 8)
        VStack(spacing: 0) {
          monitor(video, folded: true).frame(height: top)
          Color.clear.frame(height: max(0, bottom - top))
          lower.frame(maxHeight: .infinity)
        }
      } else if let region {
        let start = max(1, region.minX - 8)
        let end = min(geo.size.width, region.maxX + 8)
        HStack(spacing: 0) {
          monitor(video, folded: true).frame(width: start)
          Color.clear.frame(width: max(0, end - start))
          lower.frame(maxWidth: .infinity)
        }
      } else if geo.size.width > geo.size.height * 1.1 && geo.size.width > 540 && showBoth {
        HStack(spacing: 4) {
          monitor(true).frame(width: geo.size.width * 0.52)
          lower
        }
      } else {
        VStack(spacing: 10) {
          header()
          if video {
            if showBoth {
              desktop.frame(height: max(85, min(geo.size.width * 0.62, geo.size.height * 0.39)))
              lower
            } else {
              desktop
              if remote.mode == .view { enableControl }
            }
          } else {
            if remote.isDemo {
              Text("Practice mode · no Mac connected").font(.subheadline).foregroundStyle(
                Color.mist)
            }
            lower
          }
        }
      }
    }
    .padding(.horizontal, 16).padding(.vertical, 8)
    .onChange(of: remote.tool) { _, _ in remote.releaseDrag() }
    .disabled(remote.changing)
    .overlay {
      if remote.changing { ProgressView().padding().background(.ultraThinMaterial, in: Circle()) }
    }
    .sheet(isPresented: $hints) {
      NavigationStack {
        List {
          Label("Tap for a click. Tap with two fingers for a right click.", systemImage: "hand.tap")
          Label("Slide one finger to move. Scroll with two fingers.", systemImage: "hand.draw")
          Label(
            "Hold still briefly, then move to drag. Lift to release.",
            systemImage: "hand.point.up.left")
          Label(
            "Pinch to zoom the screen. Drag the zoomed view to pan. Tap Fit to reset.",
            systemImage: "plus.magnifyingglass")
          Label("Modifiers apply to the next key only.", systemImage: "command")
          if remote.isDemo {
            Text(
              "In practice, select a picture and use Keys to change its name. Media affects only the practice player."
            )
          }
        }.navigationTitle("Controls")
          .toolbar { Button("Done") { hints = false } }
      }
    }
  }

  func monitor(_ video: Bool, folded: Bool = false) -> some View {
    VStack(spacing: 8) {
      header(folded: folded)
      if video {
        desktop
      } else {
        Spacer()
        Image(systemName: "rectangle.and.hand.point.up.left").font(.system(size: 52))
          .foregroundStyle(Color.lime)
        Text("Remote · video off").font(.headline)
        Spacer()
      }
    }
  }

  @ViewBuilder var lower: some View {
    if remote.mode == .view {
      enableControl.frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      GeometryReader { area in
        let minH: CGFloat = remote.tool == .keys ? 299 : (remote.tool == .media ? 285 : 190)
        ScrollView {
          Controls(remote: remote, tall: area.size.height >= 515)
            .frame(width: area.size.width, height: max(minH, area.size.height))
        }.scrollDisabled(area.size.height >= minH)
      }
    }
  }

  var enableControl: some View {
    Button {
      remote.change(to: .desktop)
      full = false
    } label: {
      Label("Control", systemImage: "cursorarrow").frame(minWidth: 110)
    }.buttonStyle(Pill(selected: true))
  }

  func header(folded: Bool = false) -> some View {
    HStack(spacing: 8) {
      Menu {
        if remote.mode == .remote {
          Button("Show desktop", systemImage: "display") {
            remote.change(to: .desktop)
            full = false
          }
        } else {
          if remote.mode?.control == true {
            Button("View only", systemImage: "eye") { remote.change(to: .view) }
            Button("Switch to Remote", systemImage: "rectangle.and.hand.point.up.left") {
              remote.change(to: .remote)
              full = false
            }
          }
          Button("Fit screen", systemImage: "arrow.down.right.and.arrow.up.left") {
            zoom = 1
            pan = .zero
          }
        }
        Button("Gesture guide", systemImage: "questionmark.circle") { hints = true }
      } label: {
        Image(systemName: "ellipsis").font(.headline).frame(width: 44, height: 44).background(
          Color.raised, in: Circle())
      }.accessibilityLabel("Session menu")
      Spacer(minLength: 0)
      VStack(spacing: 3) {
        Text(remote.title).font(.headline).lineLimit(1)
        Text(
          remote.mode == .remote ? "Video off" : (remote.mode == .view ? "View only" : "Control on")
        ).font(.caption).foregroundStyle(Color.lime)
      }
      Spacer(minLength: 0)
      if remote.mode == .remote {
        Button {
          remote.change(to: .desktop)
          full = false
        } label: {
          Image(systemName: "display").frame(width: 44, height: 44).background(
            Color.raised, in: Circle())
        }
        .accessibilityLabel("Show desktop")
      } else if folded {
        Button {
          if zoom > 1 {
            zoom = 1
            pan = .zero
          } else {
            zoom = 2
          }
        } label: {
          Image(systemName: zoom > 1 ? "minus.magnifyingglass" : "plus.magnifyingglass").frame(
            width: 44, height: 44
          ).background(Color.raised, in: Circle())
        }.accessibilityLabel(zoom > 1 ? "Fit desktop" : "Zoom desktop")
      } else if remote.mode == .desktop {
        Button {
          full.toggle()
        } label: {
          Image(systemName: full ? "keyboard" : "arrow.up.left.and.arrow.down.right").frame(
            width: 44, height: 44
          ).background(Color.raised, in: Circle())
        }
        .accessibilityLabel(full ? "Show controls" : "Expand desktop")
      }
      Button("End") { remote.end() }.font(.headline).foregroundStyle(Color.white).frame(
        minWidth: 61, minHeight: 44
      ).background(Color.raised, in: Capsule())
    }.foregroundStyle(.white)
  }

  var desktop: some View {
    GeometryReader { area in
      let src = remote.picture?.size ?? CGSize(width: 640, height: 400)
      let factor = min(area.size.width / src.width, area.size.height / src.height)
      let size = CGSize(width: src.width * factor, height: src.height * factor)
      ZStack {
        if remote.isDemo || remote.picture != nil {
          ZoomSurface(remote: remote, size: size, zoom: $zoom, pan: $pan)
            .frame(width: size.width, height: size.height)
        } else {
          VStack(spacing: 12) {
            ProgressView()
            Text("Waiting for desktop").font(.subheadline).foregroundStyle(Color.mist)
          }
        }
      }
      .frame(width: area.size.width, height: area.size.height)
      .overlay(alignment: .topTrailing) {
        if zoom > 1 {
          Button("Fit") {
            zoom = 1
            pan = .zero
          }.buttonStyle(Pill()).padding(6)
        }
      }
    }
  }
}

struct ZoomSurface: View {
  let remote: Remote
  let size: CGSize
  @Binding var zoom: CGFloat
  @Binding var pan: CGSize
  @GestureState private var scale: CGFloat = 1
  @GestureState private var shift: CGSize = .zero

  func offset(_ translation: CGSize, _ z: CGFloat) -> CGSize {
    let x = size.width * (z - 1) / 2
    let y = size.height * (z - 1) / 2
    return CGSize(
      width: max(-x, min(x, pan.width + translation.width)),
      height: max(-y, min(y, pan.height + translation.height)))
  }

  var body: some View {
    let z = max(1, min(5, zoom * scale))
    let delta = offset(shift, z)
    ZStack {
      Group {
        if remote.isDemo {
          SampleDesktop(model: remote.practice)
        } else if let image = remote.picture {
          Image(uiImage: image).resizable()
        }
      }
      .frame(width: size.width, height: size.height)
      .scaleEffect(z).offset(delta)
    }
    .frame(width: size.width, height: size.height)
    .clipShape(.rect(cornerRadius: 12))
    .contentShape(Rectangle())
    .gesture(
      MagnifyGesture().updating($scale) { value, state, _ in state = value.magnification }
        .onEnded { value in
          zoom = max(1, min(5, zoom * value.magnification))
          pan = offset(.zero, zoom)
        }
    )
    .simultaneousGesture(
      DragGesture(minimumDistance: 7).updating($shift) { value, state, _ in
        state = value.translation
      }
      .onEnded { value in pan = offset(value.translation, zoom) }
    )
    .onTapGesture { p in
      guard remote.mode == .desktop else { return }
      let x = 0.5 + (p.x - size.width / 2 - delta.width) / (size.width * z)
      let y = 0.5 + (p.y - size.height / 2 - delta.height) / (size.height * z)
      remote.input(.point(x, y))
    }
    .accessibilityLabel("Mac desktop")
  }
}

struct SampleDesktop: View {
  let model: Practice
  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .topLeading) {
        Landscape()
        HStack(spacing: 14) {
          Image(systemName: "apple.logo")
          Text("Finder").bold()
          Text("File     Edit     View     Go     Window     Help")
          Spacer()
          Text("Practice").bold()
        }.font(.system(size: 11)).padding(.horizontal, 16).frame(height: 24).background(
          .white.opacity(0.52))
        HStack(spacing: 0) {
          VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
              ForEach([Color.red, .orange, .green], id: \.self) { color in
                Circle().fill(color).frame(width: 11, height: 11)
              }
            }.padding(.bottom, 12)
            Text("Favorites").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            ForEach(["Recents", "Desktop", "Documents", "Downloads", "Pictures"], id: \.self) {
              title in
              Label(title, systemImage: title == "Pictures" ? "photo" : "folder").font(
                .system(size: 12))
            }
            Spacer()
          }.padding(15).frame(width: 118).background(Color(red: 0.94, green: 0.92, blue: 0.86))
          VStack(alignment: .leading, spacing: 10) {
            Label("Pictures", systemImage: "chevron.left").font(
              .system(size: 16, weight: .semibold)
            ).padding(.leading, 8)
            LazyVGrid(
              columns: Array(repeating: GridItem(.fixed(120), spacing: 5), count: 3), spacing: 6
            ) {
              ForEach(0..<6, id: \.self) { i in
                VStack(spacing: 5) {
                  Landscape(index: [1, 0, 2, 0, 2, 1][i]).frame(width: 106, height: 64)
                    .clipShape(.rect(cornerRadius: 5)).padding(4)
                    .background(
                      model.selected == i ? Color.blue.opacity(0.35) : .clear,
                      in: .rect(cornerRadius: 8))
                  Text(model.names[i]).lineLimit(1).font(.system(size: 12, weight: .medium)).frame(
                    height: 14)
                }
              }
            }
          }.padding(14)
        }.frame(width: 522, height: 254).background(.white).clipShape(.rect(cornerRadius: 14))
          .shadow(radius: 12, y: 6).offset(x: 59, y: 62)
        HStack(spacing: 8) {
          ForEach(
            Array(
              [
                "safari.fill", "calendar", "music.note", "folder.fill", "photo", "play.fill",
                "envelope.fill", "gearshape.fill",
              ].enumerated()), id: \.offset
          ) { i, s in
            Image(systemName: s).font(.system(size: 17)).foregroundStyle(.white).frame(
              width: 29, height: 29
            )
            .background(
              [Color.blue, .orange, .pink, .cyan, .green, .indigo, .blue, .gray][i],
              in: .rect(cornerRadius: 7))
          }
        }.padding(7).background(.thinMaterial, in: .rect(cornerRadius: 13)).offset(x: 168, y: 343)
        Image(systemName: "cursorarrow").font(.system(size: 29, weight: .bold)).foregroundStyle(
          .black
        )
        .shadow(color: .white, radius: 1).offset(
          x: model.cursor.x * 640 - 4, y: model.cursor.y * 400 - 3)
      }
      .environment(\.colorScheme, .light)
      .foregroundStyle(.black)
      .frame(width: 640, height: 400).scaleEffect(geometry.size.width / 640, anchor: .topLeading)
    }
  }
}
