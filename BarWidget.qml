import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "DockModel.js" as DockModel

// The dock's button on the bar. A click opens a card with the dock's
// settings: when it is out, which edge it sits on, its background, how far
// the icons grow under the pointer, their size, how an app's windows are
// marked and which features are on. A right click opens the app grid.
//
// The card reads and writes the dock's settings file. The dock watches that
// file, so a choice made here reaches it at once, and one made in the dock's
// own menu or from a terminal shows here.
BarWidget {
  id: root

  moduleName: "sojiroh.dock"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // What the bar asks of a widget with a card: with these it also opens from
  // a key binding ({ panel = "sojiroh.dock" }) or omarchy-shell shell toggle.
  property bool opened: false
  function open() { opened = true }
  function close() { opened = false }
  function toggle() { opened = !opened }

  // One card at a time: another widget's opening closes this one.
  Connections {
    target: root.bar
    ignoreUnknownSignals: true
    function onActivePopoutChanged() {
      if (root.opened && root.bar && root.bar.activePopout !== root) root.opened = false
    }
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  DockSettings { id: settings }

  readonly property string position: DockModel.normalizePosition(settings.values.position)
  readonly property string visibility: DockModel.normalizeVisibility(settings.values.visibility)
  readonly property string background: DockModel.normalizeBackground(settings.values.background)
  readonly property real magnification: DockModel.normalizeMagnification(settings.values.magnification)
  readonly property bool magnified: magnification > 1
  // The size magnification comes back at when it is switched on again.
  property real lastMagnification: DockModel.DEFAULT_MAGNIFICATION
  onMagnificationChanged: if (magnified) lastMagnification = magnification
  readonly property int iconSize: DockModel.normalizeIconSize(settings.values.iconSize)
  readonly property string indicators: DockModel.normalizeIndicators(settings.values.indicators)
  function flag(key) { return DockModel.normalizeFlag(key, settings.values[key]) }

  // The settings that are only on or off, each with its name on the card.
  readonly property var flagOptions: {
    var labels = {
      windowPreviews: strings.t("optionWindowPreviews"),
      livePreviews: strings.t("optionLivePreviews"),
      dodgeWindows: strings.t("optionDodgeWindows"),
      bounce: strings.t("optionBounce"),
      dragOffUnpin: strings.t("optionDragOffUnpin"),
      badges: strings.t("optionBadges"),
      opticalNormalize: strings.t("optionOpticalNormalize"),
      isolateWorkspace: strings.t("optionIsolateWorkspace"),
      separateRunning: strings.t("optionSeparateRunning"),
      stacks: strings.t("optionStacks"),
      scrollToCycle: strings.t("optionScrollToCycle"),
      clickActiveMinimizes: strings.t("optionClickActiveMinimizes")
    }
    return Object.keys(DockModel.FLAGS).map(function(key) { return { key: key, label: labels[key] } })
  }

  // The bar's edge is no place for the dock, so it isn't offered.
  readonly property string barEdge: bar && !bar.barHidden ? String(bar.position || "top") : ""
  readonly property var positionOptions: [
    { value: "top", label: strings.t("positionTop") },
    { value: "bottom", label: strings.t("positionBottom") },
    { value: "left", label: strings.t("positionLeft") },
    { value: "right", label: strings.t("positionRight") }
  ].filter(function(option) { return option.value !== root.barEdge })

  readonly property color ink: Commons.Color.popups.text
  readonly property color faintInk: Qt.darker(ink, 1.4)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  // A dock drawn against the edge it sits on.
  readonly property string glyph: position === "top" ? "\u{F1513}"
    : position === "left" ? "\u{F10AA}"
    : position === "right" ? "\u{F10AB}"
    : "\u{F10A9}"

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.glyph
    tooltipText: strings.t("settings")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.close()
        if (root.bar) root.bar.run("omarchy-shell sojiroh.dock apps")
      } else {
        root.toggle()
      }
    }
  }

  component Choice: Column {
    id: choice

    property string title: ""
    property var options: []
    property string value: ""
    readonly property real groupWidth: group.implicitWidth
    signal picked(string value)

    width: parent ? parent.width : implicitWidth
    spacing: Style.space(6)

    PanelSectionHeader {
      text: choice.title
      foreground: root.ink
      fontFamily: root.fontFamily
    }

    ButtonGroup {
      id: group
      options: choice.options
      value: choice.value
      foreground: root.ink
      background: Commons.Color.popups.background
      fontFamily: root.fontFamily
      focusable: false
      onChanged: function(picked) { if (picked !== choice.value) choice.picked(picked) }
    }
  }

  PopupCard {
    id: card
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.opened
    onVisibleChanged: if (!visible) body.contentY = 0
    // As wide as its widest row of choices, whose words differ by language,
    // with the card's own padding and border around it.
    readonly property real frame: padding * 2 + Border.left(borderSpec) + Border.right(borderSpec)
    readonly property real gap: Style.space(14)
    // The room the scroll bar takes from the settings when they don't all fit.
    readonly property real gutter: body.overflows ? scrollBar.width + Style.space(4) : 0
    contentWidth: card.fittedContentWidth(Math.max(Style.space(300), visibilityChoice.groupWidth, positionChoice.groupWidth, backgroundChoice.groupWidth, indicatorsChoice.groupWidth) + gutter + frame)
    contentHeight: card.fittedContentHeight(heading.implicitHeight + gap + column.implicitHeight)

    Text {
      id: heading
      anchors.left: parent.left
      anchors.right: parent.right
      textFormat: Text.PlainText
      text: strings.t("dock")
      color: root.ink
      font.family: root.fontFamily
      font.pixelSize: Style.font.subtitle
      font.bold: true
    }

    // The settings scroll under the title where the screen is too short for
    // the whole card.
    Flickable {
      id: body
      readonly property bool overflows: contentHeight - height >= 1
      anchors.top: heading.bottom
      anchors.topMargin: card.gap
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      contentWidth: width
      contentHeight: column.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      flickableDirection: Flickable.VerticalFlick
      // A slider being dragged keeps the pointer, however it strays.
      interactive: overflows && !magnificationSlider.dragging && !iconSizeSlider.dragging

      ScrollBar.vertical: ScrollBar {
        id: scrollBar
        policy: ScrollBar.AsNeeded
      }

      WheelScroll { flickable: body }

      Column {
        id: column
        anchors.left: parent.left
        width: body.width - card.gutter
        spacing: card.gap

        Choice {
          id: visibilityChoice
          title: strings.t("visibility")
          options: [
            { value: "always", label: strings.t("visibilityAlways") },
            { value: "floating", label: strings.t("visibilityFloating") },
            { value: "first-app", label: strings.t("visibilityFirstApp") },
            { value: "hidden", label: strings.t("visibilityHidden") }
          ]
          value: root.visibility
          onPicked: function(value) { settings.set("visibility", value) }
        }

        Choice {
          id: positionChoice
          title: strings.t("position")
          options: root.positionOptions
          value: root.position
          onPicked: function(value) { settings.set("position", value) }
        }

        Choice {
          id: backgroundChoice
          title: strings.t("background")
          options: [
            { value: "auto", label: strings.t("backgroundAuto") },
            { value: "glassy", label: strings.t("backgroundGlassy") },
            { value: "none", label: strings.t("backgroundClear") }
          ]
          value: root.background
          onPicked: function(value) { settings.set("background", value) }
        }

        Column {
          width: parent.width
          spacing: Style.space(6)

          Item {
            width: parent.width
            height: Math.max(magnificationLabel.implicitHeight, magnificationSwitch.implicitHeight)

            PanelSectionHeader {
              id: magnificationLabel
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              text: strings.t("magnification")
              foreground: root.ink
              fontFamily: root.fontFamily
            }

            Text {
              textFormat: Text.PlainText
              anchors.right: magnificationSwitch.left
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              visible: root.magnified
              text: Commons.I18n.formatNumber(magnificationSlider.liveValue, 1) + "×"
              color: magnificationSlider.dragging ? root.ink : root.faintInk
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            ToggleSwitch {
              id: magnificationSwitch
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              checked: root.magnified
              onToggled: settings.set("magnification", root.magnified ? 1 : root.lastMagnification)
            }
          }

          // Saved when let go, not at every step of the way there.
          PanelSlider {
            id: magnificationSlider
            width: parent.width
            visible: root.magnified
            bar: root.bar
            minimum: 1.1
            maximum: DockModel.MAX_MAGNIFICATION
            step: 0.1
            value: root.magnification
            onReleased: function(value) { settings.set("magnification", Math.round(Math.max(minimum, Math.min(maximum, value)) * 10) / 10) }
          }
        }

        Column {
          width: parent.width
          spacing: Style.space(6)

          Item {
            width: parent.width
            height: Math.max(iconSizeLabel.implicitHeight, iconSizeValue.implicitHeight)

            PanelSectionHeader {
              id: iconSizeLabel
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              text: strings.t("iconSize")
              foreground: root.ink
              fontFamily: root.fontFamily
            }

            Text {
              id: iconSizeValue
              textFormat: Text.PlainText
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              text: Commons.I18n.formatNumber(iconSizeSlider.liveValue) + " px"
              color: iconSizeSlider.dragging ? root.ink : root.faintInk
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
          }

          PanelSlider {
            id: iconSizeSlider
            width: parent.width
            bar: root.bar
            minimum: DockModel.MIN_ICON_SIZE
            maximum: DockModel.MAX_ICON_SIZE
            step: 1
            integer: true
            value: root.iconSize
            onReleased: function(value) { settings.set("iconSize", Math.round(value)) }
          }
        }

        Choice {
          id: indicatorsChoice
          title: strings.t("indicators")
          options: [
            { value: "dots", label: strings.t("indicatorsDots") },
            { value: "dashes", label: strings.t("indicatorsDashes") },
            { value: "single", label: strings.t("indicatorsSingle") }
          ]
          value: root.indicators
          onPicked: function(value) { settings.set("indicators", value) }
        }

        Column {
          width: parent.width
          spacing: Style.space(2)

          PanelSectionHeader {
            text: strings.t("options")
            foreground: root.ink
            fontFamily: root.fontFamily
          }

          Repeater {
            model: root.flagOptions

            Item {
              id: option
              required property var modelData
              readonly property bool checked: root.flag(modelData.key)

              width: parent.width
              height: Math.max(optionLabel.implicitHeight, optionSwitch.implicitHeight)
              // Out of reach while another setting leaves it nothing to do.
              enabled: !(modelData.key === "livePreviews" && !root.flag("windowPreviews"))
                && !(modelData.key === "dodgeWindows" && root.visibility !== "floating")
              opacity: enabled ? 1 : 0.4

              Text {
                id: optionLabel
                textFormat: Text.PlainText
                anchors.left: parent.left
                anchors.right: optionSwitch.left
                anchors.rightMargin: Style.space(10)
                anchors.verticalCenter: parent.verticalCenter
                text: option.modelData.label
                elide: Text.ElideRight
                color: root.ink
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }

              // The row takes the click, and lends the switch its hover ring.
              ToggleSwitch {
                id: optionSwitch
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                checked: option.checked
                interactive: false
                cursorRing: true
                hasCursor: optionMouse.containsMouse
              }

              MouseArea {
                id: optionMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: settings.set(option.modelData.key, !option.checked)
              }
            }
          }
        }
      }
    }
  }
}
