import {TargetingMode} from "InteractionKit.lspkg/Core/Interactor/Interactor"
import Event, {PublicApi} from "InteractionKit.lspkg/Utils/Event"
import {InteractableManipulation} from "InteractionKit.lspkg/Components/Interaction/InteractableManipulation/InteractableManipulation"
import {Button} from "UIKit.lspkg/Scripts/Components/Button/Button"
import {Frame} from "UIKit.lspkg/Scripts/Components/Frame/Frame"
import {ElementContent, TextAlignment} from "UIKit.lspkg/Scripts/Components/Content/ElementContent"
import {addContentToElement} from "UIKit.lspkg/Scripts/Components/Content/ElementContentFactory"
import {FlexLayout} from "UIKit.lspkg/Scripts/Components/Layout2D/Flex/FlexLayout"
import {FlexItem} from "UIKit.lspkg/Scripts/Components/Layout2D/Flex/FlexItem"
import {FlexAlign, FlexDirection, FlexJustify} from "UIKit.lspkg/Scripts/Components/Layout2D/Flex/FlexTypes"
import {CanvasController} from "UIKit.lspkg/Scripts/Utility/CanvasController"
import {RoundedRectangle, RoundedRectBlendMode} from "UIKit.lspkg/Scripts/Visuals/RoundedRectangle/RoundedRectangle"

/** Private simulated service console. Passive view: no clutch, joints, IO or motors. */
@component
export class ReachableOperatorUI extends BaseScriptComponent {
  @ui.group_start("Service header")
  @input serviceTitle: string = "Reachable"
  @input serviceTagline: string = "One operator. More ways to be there."
  @input headerWidth: number = 48
  @input headerHeight: number = 8
  @ui.group_end
  @ui.group_start("Operator controls")
  @input controlWidth: number = 30
  @input controlHeight: number = 40
  @input controlGap: number = 0.7
  @input buttonTextSize: number = 64
  @ui.group_end
  @ui.group_start("FPV and feedback")
  @input fpvWidth: number = 26
  @input fpvHeight: number = 25
  @input statusWidth: number = 26
  @input statusHeight: number = 20
  @input bodyTextSize: number = 64
  @input titleTextSize: number = 96
  @input taglineTextSize: number = 64
  @input boundaryTextSize: number = 56
  @input @widget(new ColorWidget()) textColor: vec4 = new vec4(0.95, 0.96, 0.93, 1)
  @input @widget(new ColorWidget()) selectedColor: vec4 = new vec4(0.4, 1, 0.76, 1)
  @input @widget(new ColorWidget()) warningColor: vec4 = new vec4(1, 0.58, 0.24, 1)
  @input @widget(new ColorWidget()) panelColor: vec4 = new vec4(0.025, 0.04, 0.045, 1)
  @ui.group_end

  private readonly selectDevice = new Event<string>()
  private readonly selectTarget = new Event<string>()
  private readonly selectAction = new Event<string>()
  private readonly stop = new Event<void>()
  private readonly inputCutChanged = new Event<boolean>()
  public readonly onSelectDevice: PublicApi<string> = this.selectDevice.publicApi()
  public readonly onSelectTarget: PublicApi<string> = this.selectTarget.publicApi()
  public readonly onSelectAction: PublicApi<string> = this.selectAction.publicApi()
  public readonly onStop: PublicApi<void> = this.stop.publicApi()
  public readonly onSetInputCut: PublicApi<boolean> = this.inputCutChanged.publicApi()

  private initialized = false
  private attempted = false
  private cut = false
  private readonly hosts: {[name: string]: SceneObject} = {}
  private readonly labels: {[name: string]: ElementContent} = {}
  private readonly textValues: {[name: string]: string} = {}
  private fpv: RoundedRectangle | null = null
  private fpvTexture: Texture | null = null
  private readonly unsubscribes: (() => void)[] = []

  onAwake(): void {
    this.createEvent("OnDestroyEvent").bind(() => this.unsubscribes.forEach(unsubscribe => unsubscribe()))
    console.log("[ReachableOperatorUI] awake; passive until Main.initialize")
  }

  public initialize(): void {
    if (this.initialized) return
    if (this.attempted) throw new Error("[ReachableOperatorUI] Initialization previously failed; restart Preview before retrying")
    this.attempted = true
    const names = ["ReachableServiceHeader", "HeaderContent", "ServiceTitle", "ServiceTagline", "ServiceBoundary",
      "ReachableControlPanel", "ControlContent", "DeviceRow", "DeviceReachy", "DeviceLamp", "TargetRow", "TargetVisitor", "TargetExhibit", "TargetEdge",
      "IntentRow", "ActionAcknowledge", "ActionDirect", "ClutchHint", "SafetyRow", "StopButton", "CutInputButton", "CapabilityText",
      "ReachableFPVPanel", "FPVContent", "FPVTitle", "FPVImage", "FPVCrosshair", "FPVLegend",
      "ReachableAimStatus", "AimContent", "StatusText", "TargetText", "RequestedText", "CommandText", "RenderedText", "ReachabilityText"]
    for (const name of names) {
      const host = this.find(this.getSceneObject(), name)
      if (!host) throw new Error("[ReachableOperatorUI] Missing authored host: " + name + "; initialize stopped")
      this.hosts[name] = host
    }
    const hw = this.positive(this.headerWidth, 48), hh = this.positive(this.headerHeight, 8)
    const cw = this.positive(this.controlWidth, 30), ch = this.positive(this.controlHeight, 40)
    const fw = this.positive(this.fpvWidth, 26), fh = this.positive(this.fpvHeight, 25)
    const sw = this.positive(this.statusWidth, 26), sh = this.positive(this.statusHeight, 20)
    const gap = this.positive(this.controlGap, 0.7)
    const body = this.positive(this.bodyTextSize, 64)
    this.surface("ReachableServiceHeader", "HeaderContent", hw, hh)
    this.surface("ReachableControlPanel", "ControlContent", cw, ch)
    this.surface("ReachableFPVPanel", "FPVContent", fw, fh)
    this.surface("ReachableAimStatus", "AimContent", sw, sh)

    this.label("ServiceTitle", this.serviceTitle || "Reachable", hw - 2, 3, this.positive(this.titleTextSize, 96))
    this.label("ServiceTagline", this.serviceTagline || "One operator. More ways to be there.", hw - 2, 1.9, this.positive(this.taglineTextSize, 64))
    this.label("ServiceBoundary", "SIMULATED REMOTE SERVICE · MOTORS OFF", hw - 2, 1.9, this.positive(this.boundaryTextSize, 56))
    this.column("HeaderContent", hw - 2, hh - 1, ["ServiceTitle", "ServiceTagline", "ServiceBoundary"], [3, 1.9, 1.9], 0.2)

    // At size 64 a line measures ~1.82cm; budget full wrapped safety/capability copy.
    // Keep UIKit truncation and unscaled typography; the Flex cells own the space.
    const inner = cw - 2, two = (inner - 1.8) / 2, three = (inner - 3.6) / 3
    this.button("DeviceReachy", "Reachy Mini", two, () => this.selectDevice.invoke("reachy"))
    this.button("DeviceLamp", "Autonomous\nLamp", two, () => this.selectDevice.invoke("lamp"))
    this.row("DeviceRow", inner, ["DeviceReachy", "DeviceLamp"], [two, two])
    this.button("TargetVisitor", "Visitor", three, () => this.selectTarget.invoke("visitor"))
    this.button("TargetExhibit", "Exhibit", three, () => this.selectTarget.invoke("exhibit"))
    this.button("TargetEdge", "Limit test", three, () => this.selectTarget.invoke("edge"))
    this.row("TargetRow", inner, ["TargetVisitor", "TargetExhibit", "TargetEdge"], [three, three, three])
    this.button("ActionAcknowledge", "Acknowledge", two, () => this.selectAction.invoke("acknowledge"))
    this.button("ActionDirect", "Direct\nattention", two, () => this.selectAction.invoke("direct"))
    this.row("IntentRow", inner, ["ActionAcknowledge", "ActionDirect"], [two, two])
    this.label("ClutchHint", "OPEN HAND TO ARM\nPINCH + HOLD TO AIM · RELEASE TO STOP", inner, 8, body)
    this.button("StopButton", "STOP", two, () => this.stop.invoke(), true)
    this.button("CutInputButton", "Cut input", two, () => this.inputCutChanged.invoke(!this.cut))
    this.row("SafetyRow", inner, ["StopButton", "CutInputButton"], [two, two])
    this.label("CapabilityText", "No locomotion · no motor connection\nVoice/Muse: optional context only", inner, 6.4, body)
    this.column("ControlContent", inner, ch - 2,
      ["DeviceRow", "TargetRow", "IntentRow", "ClutchHint", "SafetyRow", "CapabilityText"], [4.8, 4.8, 4.8, 8, 4.8, 6.4], gap)

    this.label("FPVTitle", "ROBOT FPV · SIMULATED", fw - 2, 2.2, body)
    this.fpv = this.hosts.FPVImage.createComponent(RoundedRectangle.getTypeName()) as RoundedRectangle
    this.fpv.size = new vec2(fw - 2, fh - 10)
    this.fpv.cornerRadius = 0.5
    this.fpv.baseType = "Color"
    this.fpv.blendMode = RoundedRectBlendMode.Disabled
    this.fpv.opacity = 1
    this.fpv.backgroundColor = new vec4(0.05, 0.08, 0.08, 1)
    this.fpv.initialize()
    this.hosts.FPVCrosshair.getTransform().setLocalPosition(new vec3(0, 0, 0.1))
    this.label("FPVCrosshair", "+", 3, 3, 64)
    this.label("FPVLegend", "Crosshair: view center\nDot: requested target · no camera feed", fw - 2, 6, body)
    this.column("FPVContent", fw - 2, fh - 1, ["FPVTitle", "FPVImage", "FPVLegend"], [2.2, fh - 10, 6], 0.25)

    this.label("StatusText", "RELEASED · STOPPED", sw - 2, 4, body)
    this.label("TargetText", "Target: awaiting intent", sw - 2, 2.2, body)
    this.label("RequestedText", "Requested: —", sw - 2, 2.2, body)
    this.label("CommandText", "Command estimate: —", sw - 2, 2.2, body)
    this.label("RenderedText", "Rendered: unverified", sw - 2, 2.2, body)
    this.label("ReachabilityText", "No hardware feedback", sw - 2, 4.8, body)
    this.column("AimContent", sw - 2, sh - 1, ["StatusText", "TargetText", "RequestedText", "CommandText", "RenderedText", "ReachabilityText"], [4, 2.2, 2.2, 2.2, 2.2, 4.8], 0.15)
    this.initialized = true
    console.log("[ReachableOperatorUI] READY: authored hosts, UIKit controls, simulation only")
  }

  public setSelection(device: string, targetKey: string, action: string): void {
    this.selection(["DeviceReachy", "DeviceLamp"], ["Reachy Mini", "Autonomous\nLamp"], device === "reachy" ? 0 : device === "lamp" ? 1 : -1)
    this.selection(["TargetVisitor", "TargetExhibit", "TargetEdge"], ["Visitor", "Exhibit", "Limit test"], ["visitor", "exhibit", "edge"].indexOf(targetKey))
    this.selection(["ActionAcknowledge", "ActionDirect"], ["Acknowledge", "Direct\nattention"], action === "acknowledge" ? 0 : action === "direct" ? 1 : -1)
  }

  public setStatus(mode: string, detail: string, targetId: string, held: boolean): void {
    this.write("StatusText", mode.replace(/_/g, " ").toUpperCase() + (held ? " · HELD" : " · STOPPED"))
    this.write("TargetText", "Target: " + targetId)
    this.write("ClutchHint", detail + "\nOPEN HAND → PINCH + HOLD\nRELEASE TO STOP")
  }

  public setAim(requestedYawDeg: number, requestedTiltDeg: number, commandYawDeg: number, commandTiltDeg: number, errorDeg: number, reachable: boolean): void {
    this.write("RequestedText", "Requested Y/T: " + this.angle(requestedYawDeg) + " / " + this.angle(requestedTiltDeg))
    this.write("CommandText", "Command est. Y/T: " + this.angle(commandYawDeg) + " / " + this.angle(commandTiltDeg))
    this.write("ReachabilityText", (reachable ? "IN RANGE" : "UNREACHABLE") + " · error " + this.angle(errorDeg) + "\nNo hardware feedback")
    this.color("ReachabilityText", reachable ? this.mint() : this.orange())
  }

  public setRenderedAim(yawDeg: number, tiltDeg: number, verified: boolean): void {
    this.write("RenderedText", verified ? "Rendered Y/T: " + this.angle(yawDeg) + " / " + this.angle(tiltDeg) : "Rendered: unverified")
  }

  public setCapabilities(text: string): void { this.write("CapabilityText", text) }
  public setInputCut(cut: boolean): void {
    this.cut = cut
    this.write("CutInputButton", cut ? "Restore\ninput" : "Cut input")
    this.color("CutInputButton", cut ? this.orange() : this.white())
  }
  public setFPV(texture: Texture, label: string): void {
    this.write("FPVTitle", label)
    if (!this.fpv || !texture || texture === this.fpvTexture) return
    this.fpvTexture = texture
    this.fpv.texture = texture
    this.fpv.useTexture = true
    this.fpv.backgroundColor = new vec4(1, 1, 1, 1)
  }

  private positive(value: number, fallback: number): number { return Number.isFinite(value) && value > 0 ? value : fallback }
  private white(): vec4 { return this.textColor && this.textColor.w > 0 ? this.textColor : new vec4(0.95, 0.96, 0.93, 1) }
  private mint(): vec4 { return this.selectedColor && this.selectedColor.w > 0 ? this.selectedColor : new vec4(0.4, 1, 0.76, 1) }
  private orange(): vec4 { return this.warningColor && this.warningColor.w > 0 ? this.warningColor : new vec4(1, 0.58, 0.24, 1) }
  private angle(value: number): string { return Number.isFinite(value) ? (value > 0 ? "+" : "") + value.toFixed(1) + "°" : "—" }
  private find(root: SceneObject, name: string): SceneObject | null {
    if (root.name === name) return root
    for (let i = 0; i < root.getChildrenCount(); i++) {
      const found = this.find(root.getChild(i), name)
      if (found) return found
    }
    return null
  }
  private surface(name: string, contentName: string, width: number, height: number): void {
    const host = this.hosts[name]
    new CanvasController(host).ensure(new vec2(width, height))
    // One absolute layer offset on the content root. Layout preserves Z.
    const p = this.hosts[contentName].getTransform().getLocalPosition()
    this.hosts[contentName].getTransform().setLocalPosition(new vec3(p.x, p.y, 0.15))
    const frame = host.createComponent(Frame.getTypeName()) as Frame
    // System3 Frame is translucent by design. Keep its lifecycle/host contract,
    // but use a stock dark RoundedRectangle behind the light text. Disabled blend
    // does not occlude the real room on an additive display: black is transparent.
    // Content is separated at +0.15cm; busy-room readability needs Preview/device checks.
    frame.hideBody = true
    const backing = host.createComponent(RoundedRectangle.getTypeName()) as RoundedRectangle
    backing.size = new vec2(width, height)
    backing.cornerRadius = 0.6
    backing.baseType = "Color"
    backing.blendMode = RoundedRectBlendMode.Disabled
    backing.opacity = 1
    const color = this.panelColor && this.panelColor.w > 0 ? this.panelColor : new vec4(0.025, 0.04, 0.045, 1)
    backing.backgroundColor = new vec4(color.x, color.y, color.z, 1)
    backing.initialize()
    frame.autoShowHide = false
    frame.autoScaleContent = false
    frame.allowTranslation = false
    frame.allowScaling = false
    frame.interactionPlaneEnabled = false
    frame.onInitialized.add(() => {
      // Frame creates its button handler and drawer asynchronously; these setters require them.
      frame.showCloseButton = false
      frame.showFollowButton = false
      frame.margin = 0
      frame.padding = new vec2(0, 0)
      frame.innerSize = new vec2(width, height)
      const manipulation = host.getComponent(InteractableManipulation.getTypeName()) as InteractableManipulation | null
      if (manipulation) { manipulation.setCanTranslate(false); manipulation.setCanRotate(false); manipulation.setCanScale(false); manipulation.enabled = false }
      if (frame.interactionPlane) frame.interactionPlane.enabled = false
      console.log("[ReachableOperatorUI] surface ready: " + name + " " + width + "x" + height)
    })
  }
  private label(name: string, value: string, width: number, height: number, size: number): void {
    const label = addContentToElement(this.hosts[name], {
      text: value, textSize: size, sizeOverride: new vec2(width, height), textAlignment: TextAlignment.Center
    })
    label.padding = {top: 0, bottom: 0, left: 0.1, right: 0.1}
    label.useTextColorOverride = true
    label.textColorOverride = this.white()
    this.labels[name] = label
    this.textValues[name] = value
  }
  private button(name: string, value: string, width: number, handler: () => void, urgent = false): void {
    const button = this.hosts[name].createComponent(Button.getTypeName()) as Button
    button.setVariant({theme: "System3", shape: "Rectangle", style: urgent ? "Primary" : "Secondary"})
    button.size = new vec3(width, 4.8, 1)
    button.colliderFitElement = false
    button.colliderSize = new vec3(width, 4.8, 0.5)
    button.colliderCenter = new vec3(0, 0, -0.25)
    this.label(name, value, width, 4.8, this.positive(this.buttonTextSize, 64))
    button.initialize()
    // UIKit initializes to All (including Poke). Require a deliberate pinch for
    // every console button, including STOP; approach/retraction must not select.
    // The public setter refreshes IK registration after initialization.
    button.interactable.targetingMode = TargetingMode.Direct | TargetingMode.Indirect
    console.log("[ReachableOperatorUI] pinch-only " + name + " targetingMode=" + button.interactable.targetingMode)
    // UIKit Element already pairs each Target-phase up with a down. Record the
    // stock path to distinguish extra harness presses from routing; do not debounce.
    this.unsubscribes.push(button.onTriggerDown.add(event => {
      console.log("[ReachableOperatorUI] down " + name + " input=" + event.interactor.inputType + " t=" + getTime())
    }))
    this.unsubscribes.push(button.onTriggerEndOutside.add(event => {
      console.log("[ReachableOperatorUI] outside " + name + " input=" + event.interactor.inputType + " t=" + getTime())
    }))
    this.unsubscribes.push(button.onTriggerCanceled.add(event => {
      console.log("[ReachableOperatorUI] cancel " + name + " input=" + event.interactor.inputType + " t=" + getTime())
    }))
    this.unsubscribes.push(button.onTriggerUp.add(event => {
      if (!this.initialized) return
      console.log("[ReachableOperatorUI] trigger " + name + " input=" + event.interactor.inputType + " t=" + getTime())
      handler()
    }))
    if (urgent) this.color(name, this.orange())
  }
  private layout(name: string, width: number, height: number, children: string[], widths: number[], heights: number[], horizontal: boolean, gap: number): void {
    const layout = this.hosts[name].createComponent(FlexLayout.getTypeName()) as FlexLayout
    layout.autoDiscoverItemsOnStart = false
    layout.width = width; layout.height = height
    layout.direction = horizontal ? FlexDirection.Row : FlexDirection.Column
    layout.justifyContent = FlexJustify.Center
    layout.alignItems = FlexAlign.Stretch
    layout.rowGap = gap; layout.columnGap = gap
    children.forEach((child, index) => {
      const item = this.hosts[child].createComponent(FlexItem.getTypeName()) as FlexItem
      item.overrideWidth = widths[index]; item.overrideHeight = heights[index]
      item.flexGrow = 0; item.flexShrink = 0; item.order = index
      layout.addItems([item])
    })
    layout.onInitialized.add(() => layout.refreshChildren())
  }
  private row(name: string, width: number, children: string[], widths: number[]): void {
    this.layout(name, width, 4.8, children, widths, children.map(() => 4.8), true, 1.8)
  }
  private column(name: string, width: number, height: number, children: string[], heights: number[], gap: number): void {
    this.layout(name, width, height, children, children.map(() => width), heights, false, gap)
  }
  private write(name: string, value: string): void {
    if (!this.labels[name] || this.textValues[name] === value) return
    this.textValues[name] = value
    this.labels[name].text = value
  }
  private color(name: string, value: vec4): void { if (this.labels[name]) this.labels[name].textColorOverride = value }
  private selection(names: string[], titles: string[], selected: number): void {
    names.forEach((name, index) => {
      this.write(name, (index === selected ? "✓ " : "") + titles[index])
      this.color(name, index === selected ? this.mint() : this.white())
    })
  }
}
