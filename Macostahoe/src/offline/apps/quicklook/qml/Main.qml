import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Effects
import QtMultimedia

Window {
    id: win

    readonly property bool dark: controller ? controller.darkMode : true
    readonly property color accentColor: controller ? controller.accentColor : (dark ? "#0a84ff" : "#007aff")
    readonly property bool isFullscreen: win.visibility === Window.FullScreen
    readonly property real cornerRadius: isFullscreen ? 0 : 20

    readonly property bool isPlaying: player.playbackState === MediaPlayer.PlayingState
    property bool loopPlayback: false
    property bool showRemainingTime: false
    property real playbackRateValue: 1.0
    property real savedVolume: 0.85
    property bool userActivityActive: true
    property string osdText: ""
    property string osdIcon: ""
    readonly property bool topHudHovered: topHudHover.hovered
    readonly property bool controlHudHovered: ccHover.hovered
    property bool sizedFromVideo: false

    readonly property bool hudVisible: !isPlaying
        || userActivityActive
        || topHudHovered
        || controlHudHovered
        || scrubber.pressed
        || volumeSlider.pressed

    width: controller ? controller.targetWidth : 960
    height: controller ? controller.targetHeight : 540
    minimumWidth: 520
    minimumHeight: 320
    visible: false
    color: "transparent"
    title: controller && controller.fileName ? controller.fileName : "Quick Look"
    flags: Qt.Window | Qt.FramelessWindowHint

    onWidthChanged: syncBlur()
    onHeightChanged: syncBlur()
    onVisibleChanged: {
        if (visible) {
            syncBlur();
            rootItem.forceActiveFocus();
        }
    }
    onIsFullscreenChanged: syncBlur()

    function syncBlur() {
        if (controller && visible) {
            controller.applyRoundedBlur(Math.round(width), Math.round(height), Math.round(cornerRadius), isFullscreen);
        }
    }

    function bumpHud() {
        userActivityActive = true;
        hudIdleTimer.restart();
    }

    function showOsd(icon, text) {
        osdIcon = icon;
        osdText = text;
        osdPill.opacity = 1.0;
        osdFadeTimer.restart();
    }

    function togglePlayPause() {
        bumpHud();
        if (player.playbackState === MediaPlayer.PlayingState) {
            player.pause();
            showOsd("pause", "Paused");
        } else {
            if (player.mediaStatus === MediaPlayer.EndOfMedia) {
                player.position = 0;
            }
            player.play();
            showOsd("play", "Playing");
        }
    }

    function seekRelative(deltaMs) {
        bumpHud();
        const dur = Math.max(0, player.duration);
        if (dur <= 0) return;
        const target = Math.max(0, Math.min(dur, player.position + deltaMs));
        player.position = target;
        const secs = Math.round(Math.abs(deltaMs) / 1000);
        showOsd(deltaMs < 0 ? "back10" : "fwd10", (deltaMs < 0 ? "−" : "+") + secs + "s");
    }

    function adjustVolume(delta) {
        bumpHud();
        audioOut.muted = false;
        const next = Math.max(0.0, Math.min(1.0, audioOut.volume + delta));
        audioOut.volume = next;
        savedVolume = next;
        showOsd(next <= 0.001 ? "muted" : "volume", Math.round(next * 100) + "%");
    }

    function toggleMute() {
        bumpHud();
        audioOut.muted = !audioOut.muted;
        showOsd(audioOut.muted ? "muted" : "volume", audioOut.muted ? "Muted" : Math.round(audioOut.volume * 100) + "%");
    }

    function toggleFullscreen() {
        bumpHud();
        if (isFullscreen) {
            win.showNormal();
        } else {
            win.showFullScreen();
        }
    }

    function cycleSpeed() {
        bumpHud();
        const speeds = [0.5, 1.0, 1.25, 1.5, 2.0];
        let idx = speeds.indexOf(playbackRateValue);
        idx = (idx + 1) % speeds.length;
        playbackRateValue = speeds[idx];
        player.playbackRate = playbackRateValue;
        showOsd("", playbackRateValue + "× Speed");
    }

    function formatTime(ms) {
        const totalSecs = Math.max(0, Math.floor(ms / 1000));
        const hrs = Math.floor(totalSecs / 3600);
        const mins = Math.floor((totalSecs % 3600) / 60);
        const secs = totalSecs % 60;
        const ss = secs < 10 ? "0" + secs : "" + secs;
        if (hrs > 0) {
            const mm = mins < 10 ? "0" + mins : "" + mins;
            return hrs + ":" + mm + ":" + ss;
        }
        return mins + ":" + ss;
    }

    Connections {
        target: controller
        function onPlayRequested() {
            win.sizedFromVideo = false;
            player.stop();
            player.source = controller.sourceUrl;
            player.playbackRate = win.playbackRateValue;
            player.play();
            win.bumpHud();
            rootItem.forceActiveFocus();
        }
        function onStopRequested() {
            player.stop();
            player.source = "";
        }
    }

    Timer {
        id: hudIdleTimer
        interval: 2600
        onTriggered: {
            if (win.isPlaying && !win.topHudHovered && !win.controlHudHovered && !scrubber.pressed && !volumeSlider.pressed) {
                win.userActivityActive = false;
            }
        }
    }

    Timer {
        id: osdFadeTimer
        interval: 850
        onTriggered: osdPill.opacity = 0.0
    }

    Timer {
        id: clickDelayTimer
        interval: 175
        onTriggered: win.togglePlayPause()
    }

    Item {
        id: rootItem
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_K) {
                win.togglePlayPause();
                event.accepted = true;
            } else if (event.key === Qt.Key_Escape || event.key === Qt.Key_Q) {
                if (win.isFullscreen) {
                    win.showNormal();
                } else if (controller) {
                    controller.closePreview();
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_Left) {
                win.seekRelative(-5000);
                event.accepted = true;
            } else if (event.key === Qt.Key_Right) {
                win.seekRelative(5000);
                event.accepted = true;
            } else if (event.key === Qt.Key_J) {
                win.seekRelative(-10000);
                event.accepted = true;
            } else if (event.key === Qt.Key_L) {
                win.seekRelative(10000);
                event.accepted = true;
            } else if (event.key === Qt.Key_Up) {
                win.adjustVolume(0.05);
                event.accepted = true;
            } else if (event.key === Qt.Key_Down) {
                win.adjustVolume(-0.05);
                event.accepted = true;
            } else if (event.key === Qt.Key_M) {
                win.toggleMute();
                event.accepted = true;
            } else if (event.key === Qt.Key_F || event.key === Qt.Key_F11) {
                win.toggleFullscreen();
                event.accepted = true;
            } else if (event.key === Qt.Key_R) {
                win.loopPlayback = !win.loopPlayback;
                win.showOsd("loop", win.loopPlayback ? "Loop On" : "Loop Off");
                event.accepted = true;
            }
        }

        // Outer Liquid Glass Cinema Shell (KWin Acrylic Blur sits behind this)
        Rectangle {
            id: glassShell
            anchors.fill: parent
            radius: win.cornerRadius
            color: win.dark ? Qt.rgba(0.05, 0.05, 0.07, 0.86) : Qt.rgba(0.08, 0.08, 0.11, 0.84)
        }

        // Direct native VideoOutput (no layer.enabled/MultiEffect wrapper that breaks HiDPI Y-coords)
        Item {
            id: videoStage
            anchors.fill: parent
            anchors.margins: win.isFullscreen ? 0 : 8

            MediaPlayer {
                id: player
                audioOutput: AudioOutput {
                    id: audioOut
                    volume: win.savedVolume
                }
                videoOutput: videoOutput
                loops: win.loopPlayback ? MediaPlayer.Infinite : 1
                onMediaStatusChanged: {
                    if (mediaStatus === MediaPlayer.LoadedMedia || mediaStatus === MediaPlayer.BufferedMedia) {
                        const vs = videoOutput.videoSink ? videoOutput.videoSink.videoSize : Qt.size(0, 0);
                        if (controller) {
                            controller.formatMediaInfo(duration, vs.width, vs.height);
                            if (!win.sizedFromVideo && vs.width > 0 && vs.height > 0) {
                                win.sizedFromVideo = true;
                                controller.updateAspectSize(vs.width, vs.height);
                            }
                        }
                    } else if (mediaStatus === MediaPlayer.EndOfMedia && !win.loopPlayback) {
                        win.bumpHud();
                    }
                }
            }

            VideoOutput {
                id: videoOutput
                anchors.fill: parent
                fillMode: VideoOutput.PreserveAspectFit
            }
        }

        // Subtle outer liquid glass shell rim around the entire window
        GlassRim {
            anchors.fill: parent
            visible: !win.isFullscreen
            cornerRadius: win.cornerRadius
            lineWidth: 1.15
            lightMode: !win.dark
            panelHighlight: true
            fadeSides: false
            brightRim: false
            glowStrength: 0.55
            z: 20
        }

        // Video surface interaction (hover to show HUD, click to play/pause, double-click for fullscreen)
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: win.hudVisible ? Qt.ArrowCursor : Qt.BlankCursor
            onPositionChanged: win.bumpHud()
            onEntered: win.bumpHud()
            onClicked: mouse => {
                if (mouse.button === Qt.LeftButton) {
                    clickDelayTimer.restart();
                }
            }
            onDoubleClicked: mouse => {
                if (mouse.button === Qt.LeftButton) {
                    clickDelayTimer.stop();
                    win.toggleFullscreen();
                }
            }
        }

        // =========================================================================
        // TOP FLOATING LIQUID GLASS HEADER BAR
        // =========================================================================
        Item {
            id: topHud
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: win.isFullscreen ? 18 : 14
            anchors.leftMargin: win.isFullscreen ? 22 : 16
            anchors.rightMargin: win.isFullscreen ? 22 : 16
            height: 44
            z: 10
            opacity: win.hudVisible ? 1.0 : 0.0
            visible: opacity > 0.01
            transform: Translate {
                y: win.hudVisible ? 0 : -8
                Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            }
            Behavior on opacity { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }

            Item {
                id: topHudMask
                anchors.fill: parent
                visible: false
                layer.enabled: true
                Rectangle {
                    anchors.fill: parent
                    radius: 22
                    color: "#ffffff"
                }
            }

            ShaderEffectSource {
                id: topBackdropSrc
                anchors.fill: parent
                sourceItem: videoOutput
                sourceRect: Qt.rect(topHud.x - videoStage.x, topHud.y - videoStage.y, topHud.width, topHud.height)
                live: topHud.visible
                visible: false
            }

            MultiEffect {
                anchors.fill: parent
                source: topBackdropSrc
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 0.88
                blurMax: 38
                saturation: 0.25
                maskEnabled: true
                maskSource: topHudMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }

            Rectangle {
                anchors.fill: parent
                radius: 22
                gradient: Gradient {
                    GradientStop {
                        position: 0.0
                        color: win.dark ? Qt.rgba(0.18, 0.19, 0.22, 0.62) : Qt.rgba(0.96, 0.97, 0.99, 0.72)
                    }
                    GradientStop {
                        position: 1.0
                        color: win.dark ? Qt.rgba(0.10, 0.11, 0.13, 0.56) : Qt.rgba(0.90, 0.92, 0.96, 0.64)
                    }
                }
            }

            GlassRim {
                anchors.fill: parent
                cornerRadius: 22
                lineWidth: 1.2
                lightMode: !win.dark
                panelHighlight: true
                brightRim: true
                fadeSides: true
                glowStrength: 0.95
            }

            HoverHandler {
                id: topHudHover
                onHoveredChanged: if (hovered) win.bumpHud()
            }

            // Drag window from top glass header
            MouseArea {
                anchors.fill: parent
                onPressed: mouse => {
                    if (mouse.button === Qt.LeftButton && !win.isFullscreen) {
                        win.startSystemMove();
                    }
                }
                onDoubleClicked: win.toggleFullscreen()
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 10
                spacing: 12

                // Authentic macOS Traffic Lights
                Row {
                    id: trafficCluster
                    spacing: 8
                    property bool groupHovered: trafficHover.hovered

                    HoverHandler {
                        id: trafficHover
                    }

                    Repeater {
                        model: [
                            { kind: "close", fill: "#ff5f57", border: "#e0443e", glyph: "×", glyphColor: "#4d0000" },
                            { kind: "min",   fill: "#febc2e", border: "#d89e24", glyph: "−", glyphColor: "#5a3d00" },
                            { kind: "max",   fill: "#28c840", border: "#1aab29", glyph: "+", glyphColor: "#004d0d" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            width: 13
                            height: 13
                            radius: 6.5
                            color: dotArea.pressed ? Qt.darker(modelData.fill, 1.18) : modelData.fill
                            border.width: 0.75
                            border.color: modelData.border

                            Text {
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: -0.5
                                text: modelData.glyph
                                color: modelData.glyphColor
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                visible: trafficCluster.groupHovered || dotArea.containsMouse
                            }

                            MouseArea {
                                id: dotArea
                                anchors.fill: parent
                                anchors.margins: -3
                                hoverEnabled: true
                                onClicked: {
                                    if (modelData.kind === "close" && controller) {
                                        controller.closePreview();
                                    } else if (modelData.kind === "min") {
                                        win.showMinimized();
                                    } else if (modelData.kind === "max") {
                                        win.toggleFullscreen();
                                    }
                                }
                            }
                        }
                    }
                }

                // Title + metadata badge
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        Layout.maximumWidth: 360
                        text: controller ? controller.fileName : ""
                        color: win.dark ? "#f5f5f7" : "#1d1d1f"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideMiddle
                        verticalAlignment: Text.AlignVCenter
                    }

                    Rectangle {
                        visible: controller && controller.mediaSubtitle.length > 0
                        implicitWidth: metaText.implicitWidth + 14
                        implicitHeight: 21
                        radius: 10.5
                        color: win.dark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0, 0, 0, 0.08)
                        border.width: 0.6
                        border.color: win.dark ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(0, 0, 0, 0.10)

                        Text {
                            id: metaText
                            anchors.centerIn: parent
                            text: controller ? controller.mediaSubtitle : ""
                            color: win.dark ? "#d1d1d6" : "#48484a"
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }
                    }

                    Item { Layout.fillWidth: true }
                }

                // "Open" in Default Player pill
                Rectangle {
                    id: openBtn
                    implicitWidth: openRow.implicitWidth + 18
                    implicitHeight: 28
                    radius: 14
                    color: openArea.pressed
                        ? (win.dark ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(0, 0, 0, 0.16))
                        : (openArea.containsMouse
                            ? (win.dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.11))
                            : (win.dark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0, 0, 0, 0.06)))
                    border.width: 0.8
                    border.color: win.dark ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(0, 0, 0, 0.12)
                    scale: openArea.pressed ? 0.96 : 1.0
                    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                    Row {
                        id: openRow
                        anchors.centerIn: parent
                        spacing: 5
                        GlassIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            iconName: "open"
                            iconSize: 13
                            iconColor: win.dark ? "#f5f5f7" : "#1d1d1f"
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Open"
                            color: win.dark ? "#f5f5f7" : "#1d1d1f"
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                    }

                    MouseArea {
                        id: openArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: win.bumpHud()
                        onClicked: if (controller) controller.openWithDefault()
                    }
                }
            }
        }

        // =========================================================================
        // CENTER LIQUID GLASS OSD FEEDBACK PILL
        // =========================================================================
        Item {
            id: osdPill
            anchors.centerIn: parent
            width: Math.max(96, osdContent.implicitWidth + 34)
            height: 44
            opacity: 0.0
            visible: opacity > 0.01
            z: 12
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.fill: parent
                radius: 22
                color: win.dark ? Qt.rgba(0.11, 0.12, 0.15, 0.72) : Qt.rgba(0.96, 0.97, 0.99, 0.80)
            }
            GlassRim {
                anchors.fill: parent
                cornerRadius: 22
                lineWidth: 1.15
                lightMode: !win.dark
                brightRim: true
                fadeSides: true
            }
            Row {
                id: osdContent
                anchors.centerIn: parent
                spacing: 8
                GlassIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: win.osdIcon.length > 0
                    iconName: win.osdIcon || "play"
                    iconSize: 16
                    iconColor: win.dark ? "#ffffff" : "#1d1d1f"
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.osdText
                    color: win.dark ? "#ffffff" : "#1d1d1f"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
            }
        }

        // =========================================================================
        // BOTTOM FLOATING LIQUID GLASS CONTROL CENTRE HUD
        // =========================================================================
        Item {
            id: controlCenter
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: win.isFullscreen ? 28 : 18
            width: Math.min(parent.width - 36, 680)
            height: 100
            z: 10
            opacity: win.hudVisible ? 1.0 : 0.0
            visible: opacity > 0.01
            transform: Translate {
                y: win.hudVisible ? 0 : 12
                Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            }
            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            // Soft exterior drop shadow below the floating Control Centre glass panel
            Rectangle {
                anchors.fill: parent
                anchors.topMargin: 5
                anchors.bottomMargin: -5
                anchors.leftMargin: -4
                anchors.rightMargin: -4
                radius: 30
                color: win.dark ? Qt.rgba(0, 0, 0, 0.42) : Qt.rgba(0, 0, 0, 0.22)
            }

            Item {
                id: ccMask
                anchors.fill: parent
                visible: false
                layer.enabled: true
                Rectangle {
                    anchors.fill: parent
                    radius: 26
                    color: "#ffffff"
                }
            }

            ShaderEffectSource {
                id: ccBackdropSrc
                anchors.fill: parent
                sourceItem: videoOutput
                sourceRect: Qt.rect(controlCenter.x - videoStage.x, controlCenter.y - videoStage.y, controlCenter.width, controlCenter.height)
                live: controlCenter.visible
                visible: false
            }

            MultiEffect {
                anchors.fill: parent
                source: ccBackdropSrc
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 0.90
                blurMax: 42
                saturation: 0.28
                maskEnabled: true
                maskSource: ccMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }

            // Tahoe Liquid Glass frosted fill + top meniscus sheen
            Rectangle {
                anchors.fill: parent
                radius: 26
                gradient: Gradient {
                    GradientStop {
                        position: 0.0
                        color: win.dark ? Qt.rgba(0.20, 0.21, 0.25, 0.60) : Qt.rgba(0.98, 0.98, 1.00, 0.74)
                    }
                    GradientStop {
                        position: 0.45
                        color: win.dark ? Qt.rgba(0.13, 0.14, 0.17, 0.54) : Qt.rgba(0.93, 0.95, 0.98, 0.66)
                    }
                    GradientStop {
                        position: 1.0
                        color: win.dark ? Qt.rgba(0.10, 0.11, 0.14, 0.62) : Qt.rgba(0.89, 0.91, 0.95, 0.72)
                    }
                }
            }

            // Specular Liquid Glass Fresnel rim around the Control Centre dock
            GlassRim {
                anchors.fill: parent
                cornerRadius: 26
                lineWidth: 1.3
                lightMode: !win.dark
                panelHighlight: true
                brightRim: true
                fadeSides: true
                glowStrength: 1.05
            }

            HoverHandler {
                id: ccHover
                onHoveredChanged: if (hovered) win.bumpHud()
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.topMargin: 11
                anchors.bottomMargin: 11
                spacing: 8

                // Row 1: Elapsed Time + Liquid Glass Scrubber + Total/Remaining Time
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Text {
                        Layout.preferredWidth: 46
                        text: win.formatTime(scrubber.pressed ? scrubber.value : player.position)
                        color: win.dark ? "#f5f5f7" : "#1d1d1f"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        horizontalAlignment: Text.AlignRight
                    }

                    Item {
                        Layout.fillWidth: true
                        height: 26

                        TahoeGlassSlider {
                            id: scrubber
                            anchors.fill: parent
                            dark: win.dark
                            accentColor: win.accentColor
                            from: 0
                            to: Math.max(1, player.duration)
                            enabled: player.duration > 0

                            Binding {
                                target: scrubber
                                property: "value"
                                value: player.position
                                when: !scrubber.pressed
                            }

                            onMoved: {
                                win.bumpHud();
                                player.position = Math.round(value);
                            }
                            onPressedChanged: win.bumpHud()
                        }

                        // Floating Liquid Glass hover timestamp pill
                        Rectangle {
                            id: hoverTimePill
                            visible: (scrubber.hoverActive || scrubber.pressed) && player.duration > 0
                            y: -30
                            x: Math.max(0, Math.min(parent.width - width,
                                (scrubber.pressed ? (scrubber.handle.x + scrubber.handle.width / 2) : scrubber.hoverX) - width / 2))
                            width: hoverTimeLbl.implicitWidth + 14
                            height: 22
                            radius: 11
                            color: win.dark ? Qt.rgba(0.12, 0.13, 0.16, 0.86) : Qt.rgba(0.98, 0.98, 1.0, 0.92)
                            border.width: 0.8
                            border.color: win.dark ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(0, 0, 0, 0.14)

                            Text {
                                id: hoverTimeLbl
                                anchors.centerIn: parent
                                text: win.formatTime(scrubber.pressed
                                    ? scrubber.value
                                    : Math.round(scrubber.hoverRatio * player.duration))
                                color: win.dark ? "#ffffff" : "#1d1d1f"
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                            }
                        }
                    }

                    MouseArea {
                        Layout.preferredWidth: 50
                        Layout.preferredHeight: 20
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            win.bumpHud();
                            win.showRemainingTime = !win.showRemainingTime;
                        }
                        Text {
                            anchors.fill: parent
                            text: win.showRemainingTime && player.duration > 0
                                ? "−" + win.formatTime(Math.max(0, player.duration - (scrubber.pressed ? scrubber.value : player.position)))
                                : win.formatTime(player.duration)
                            color: win.dark ? "#c7c7cc" : "#525257"
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            verticalAlignment: Text.AlignVCenter
                            horizontalAlignment: Text.AlignLeft
                        }
                    }
                }

                // Row 2: Control Centre Pills (Left: Speed/Loop | Center: -10s, Play/Pause, +10s | Right: Volume + Fullscreen)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    // Left cluster: Speed + Loop
                    Row {
                        spacing: 7
                        Layout.alignment: Qt.AlignVCenter

                        // Speed pill
                        Rectangle {
                            width: 44
                            height: 30
                            radius: 15
                            color: speedArea.pressed
                                ? (win.dark ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(0, 0, 0, 0.16))
                                : (speedArea.containsMouse
                                    ? (win.dark ? Qt.rgba(1, 1, 1, 0.17) : Qt.rgba(0, 0, 0, 0.10))
                                    : (win.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.06)))
                            border.width: 0.8
                            border.color: win.dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.10)
                            scale: speedArea.pressed ? 0.94 : 1.0
                            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                            Text {
                                anchors.centerIn: parent
                                text: win.playbackRateValue + "×"
                                color: win.playbackRateValue !== 1.0 ? win.accentColor : (win.dark ? "#f5f5f7" : "#1d1d1f")
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }

                            MouseArea {
                                id: speedArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: win.bumpHud()
                                onClicked: win.cycleSpeed()
                            }
                        }

                        // Loop toggle pill
                        Rectangle {
                            width: 34
                            height: 30
                            radius: 15
                            color: win.loopPlayback
                                ? Qt.rgba(win.accentColor.r, win.accentColor.g, win.accentColor.b, win.dark ? 0.34 : 0.22)
                                : (loopArea.containsMouse
                                    ? (win.dark ? Qt.rgba(1, 1, 1, 0.17) : Qt.rgba(0, 0, 0, 0.10))
                                    : (win.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.06)))
                            border.width: 0.8
                            border.color: win.loopPlayback
                                ? Qt.rgba(win.accentColor.r, win.accentColor.g, win.accentColor.b, 0.65)
                                : (win.dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.10))
                            scale: loopArea.pressed ? 0.94 : 1.0
                            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                            GlassIcon {
                                anchors.centerIn: parent
                                iconName: "loop"
                                iconSize: 15
                                iconColor: win.loopPlayback ? win.accentColor : (win.dark ? "#f5f5f7" : "#1d1d1f")
                            }

                            MouseArea {
                                id: loopArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: win.bumpHud()
                                onClicked: {
                                    win.bumpHud();
                                    win.loopPlayback = !win.loopPlayback;
                                }
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Center transport cluster
                    Row {
                        spacing: 12
                        Layout.alignment: Qt.AlignVCenter

                        // Skip -10s
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 34
                            height: 34
                            radius: 17
                            color: backArea.pressed
                                ? (win.dark ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(0, 0, 0, 0.16))
                                : (backArea.containsMouse
                                    ? (win.dark ? Qt.rgba(1, 1, 1, 0.17) : Qt.rgba(0, 0, 0, 0.10))
                                    : (win.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)))
                            border.width: 0.75
                            border.color: win.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.09)
                            scale: backArea.pressed ? 0.92 : 1.0
                            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                            GlassIcon {
                                anchors.centerIn: parent
                                iconName: "back10"
                                iconSize: 18
                                iconColor: win.dark ? "#f5f5f7" : "#1d1d1f"
                            }

                            MouseArea {
                                id: backArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: win.bumpHud()
                                onClicked: win.seekRelative(-10000)
                            }
                        }

                        // Hero Play / Pause Liquid Glass Circle
                        Item {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 44
                            height: 44
                            scale: playArea.pressed ? 0.92 : (playArea.containsMouse ? 1.05 : 1.0)
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.15 } }

                            Rectangle {
                                anchors.fill: parent
                                radius: 22
                                gradient: Gradient {
                                    GradientStop {
                                        position: 0.0
                                        color: win.dark ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(1, 1, 1, 0.88)
                                    }
                                    GradientStop {
                                        position: 1.0
                                        color: win.dark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0.92, 0.94, 0.98, 0.72)
                                    }
                                }
                            }
                            GlassRim {
                                anchors.fill: parent
                                cornerRadius: 22
                                lineWidth: 1.15
                                lightMode: !win.dark
                                brightRim: true
                                fadeSides: false
                                glowStrength: 0.9
                            }

                            GlassIcon {
                                anchors.centerIn: parent
                                anchors.horizontalCenterOffset: win.isPlaying ? 0 : 1
                                iconName: win.isPlaying ? "pause" : "play"
                                iconSize: 20
                                iconColor: win.dark ? "#ffffff" : "#1d1d1f"
                            }

                            MouseArea {
                                id: playArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: win.bumpHud()
                                onClicked: win.togglePlayPause()
                            }
                        }

                        // Skip +10s
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 34
                            height: 34
                            radius: 17
                            color: fwdArea.pressed
                                ? (win.dark ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(0, 0, 0, 0.16))
                                : (fwdArea.containsMouse
                                    ? (win.dark ? Qt.rgba(1, 1, 1, 0.17) : Qt.rgba(0, 0, 0, 0.10))
                                    : (win.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)))
                            border.width: 0.75
                            border.color: win.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.09)
                            scale: fwdArea.pressed ? 0.92 : 1.0
                            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                            GlassIcon {
                                anchors.centerIn: parent
                                iconName: "fwd10"
                                iconSize: 18
                                iconColor: win.dark ? "#f5f5f7" : "#1d1d1f"
                            }

                            MouseArea {
                                id: fwdArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: win.bumpHud()
                                onClicked: win.seekRelative(10000)
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Right cluster: Volume Icon + Liquid Glass Volume Slider + Fullscreen
                    Row {
                        spacing: 8
                        Layout.alignment: Qt.AlignVCenter

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 30
                            height: 30
                            radius: 15
                            color: muteArea.containsMouse
                                ? (win.dark ? Qt.rgba(1, 1, 1, 0.17) : Qt.rgba(0, 0, 0, 0.10))
                                : "transparent"

                            GlassIcon {
                                anchors.centerIn: parent
                                iconName: (audioOut.muted || audioOut.volume <= 0.01) ? "muted" : "volume"
                                iconSize: 16
                                iconColor: win.dark ? "#f5f5f7" : "#1d1d1f"
                            }

                            MouseArea {
                                id: muteArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: win.bumpHud()
                                onClicked: win.toggleMute()
                            }
                        }

                        TahoeGlassSlider {
                            id: volumeSlider
                            anchors.verticalCenter: parent.verticalCenter
                            width: 90
                            height: 22
                            compact: true
                            dark: win.dark
                            ink: win.dark ? "#ffffff" : "#1d1d1f"
                            accentColor: win.accentColor
                            from: 0.0
                            to: 1.0
                            value: audioOut.muted ? 0.0 : audioOut.volume
                            onMoved: {
                                win.bumpHud();
                                audioOut.muted = (value <= 0.005);
                                audioOut.volume = value;
                                win.savedVolume = value;
                            }
                            onPressedChanged: win.bumpHud()
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 30
                            height: 30
                            radius: 15
                            color: fsArea.pressed
                                ? (win.dark ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(0, 0, 0, 0.16))
                                : (fsArea.containsMouse
                                    ? (win.dark ? Qt.rgba(1, 1, 1, 0.17) : Qt.rgba(0, 0, 0, 0.10))
                                    : (win.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.06)))
                            border.width: 0.8
                            border.color: win.dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.10)
                            scale: fsArea.pressed ? 0.94 : 1.0
                            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                            GlassIcon {
                                anchors.centerIn: parent
                                iconName: win.isFullscreen ? "unfullscreen" : "fullscreen"
                                iconSize: 14
                                iconColor: win.dark ? "#f5f5f7" : "#1d1d1f"
                            }

                            MouseArea {
                                id: fsArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: win.bumpHud()
                                onClicked: win.toggleFullscreen()
                            }
                        }
                    }
                }
            }
        }

        // =========================================================================
        // EDGE / CORNER RESIZE HANDLES (when not fullscreen)
        // =========================================================================
        MouseArea {
            visible: !win.isFullscreen
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.leftMargin: 12; anchors.rightMargin: 12; height: 6
            cursorShape: Qt.SizeVerCursor; z: 30
            onPressed: win.startSystemResize(Qt.TopEdge)
        }
        MouseArea {
            visible: !win.isFullscreen
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.leftMargin: 12; anchors.rightMargin: 12; height: 6
            cursorShape: Qt.SizeVerCursor; z: 30
            onPressed: win.startSystemResize(Qt.BottomEdge)
        }
        MouseArea {
            visible: !win.isFullscreen
            anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.left: parent.left
            anchors.topMargin: 12; anchors.bottomMargin: 12; width: 6
            cursorShape: Qt.SizeHorCursor; z: 30
            onPressed: win.startSystemResize(Qt.LeftEdge)
        }
        MouseArea {
            visible: !win.isFullscreen
            anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.right: parent.right
            anchors.topMargin: 12; anchors.bottomMargin: 12; width: 6
            cursorShape: Qt.SizeHorCursor; z: 30
            onPressed: win.startSystemResize(Qt.RightEdge)
        }
        MouseArea {
            visible: !win.isFullscreen
            anchors.top: parent.top; anchors.left: parent.left; width: 12; height: 12
            cursorShape: Qt.SizeFDiagCursor; z: 31
            onPressed: win.startSystemResize(Qt.TopEdge | Qt.LeftEdge)
        }
        MouseArea {
            visible: !win.isFullscreen
            anchors.top: parent.top; anchors.right: parent.right; width: 12; height: 12
            cursorShape: Qt.SizeBDiagCursor; z: 31
            onPressed: win.startSystemResize(Qt.TopEdge | Qt.RightEdge)
        }
        MouseArea {
            visible: !win.isFullscreen
            anchors.bottom: parent.bottom; anchors.left: parent.left; width: 12; height: 12
            cursorShape: Qt.SizeBDiagCursor; z: 31
            onPressed: win.startSystemResize(Qt.BottomEdge | Qt.LeftEdge)
        }
        MouseArea {
            visible: !win.isFullscreen
            anchors.bottom: parent.bottom; anchors.right: parent.right; width: 12; height: 12
            cursorShape: Qt.SizeFDiagCursor; z: 31
            onPressed: win.startSystemResize(Qt.BottomEdge | Qt.RightEdge)
        }
    }
}
