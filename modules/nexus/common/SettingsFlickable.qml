import QtQuick
import QtQuick.Controls
import Caelestia.Config
import qs.services

Flickable {
    id: pageView
    SettingsScroll { view: pageView }
    // Keep long settings pages clipped without an offscreen mask texture.
    clip: true
    flickableDirection: Flickable.VerticalFlick
    boundsBehavior: Flickable.StopAtBounds
    maximumFlickVelocity: 3000

    ScrollBar.vertical: ScrollBar {
        id: scrollBar
        minimumSize: 0.05
        contentItem: Rectangle {
            implicitWidth: Tokens.padding.extraSmall
            implicitHeight: Tokens.padding.extraLarge
            radius: width / 2
            color: Colours.palette.m3secondary
            opacity: scrollBar.active ? 0.7 : 0
        }
    }
}
