import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "DockModel.js" as DockModel

// The dock's button on the bar. A click opens a card with the dock's
// settings: when it is out, which edge it sits on, its background and how far
// the icons grow under the pointer. A right click opens the app grid.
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
    // As wide as its widest row of choices, whose words differ by language,
    // with the card's own padding and border around it.
    readonly property real frame: padding * 2 + Border.left(borderSpec) + Border.right(borderSpec)
    contentWidth: card.fittedContentWidth(Math.max(Style.space(300), visibilityChoice.groupWidth, positionChoice.groupWidth, backgroundChoice.groupWidth) + frame)
    contentHeight: card.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(14)

      Text {
        textFormat: Text.PlainText
        text: strings.t("dock")
        color: root.ink
        font.family: root.fontFamily
        font.pixelSize: Style.font.subtitle
        font.bold: true
      }

      Choice {
        id: visibilityChoice
        title: strings.t("visibility")
        options: [
          { value: "always", label: strings.t("visibilityAlways") },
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
    }
  }
}
