/*
    SPDX-FileCopyrightText: 2014 Aleix Pol Gonzalez <aleixpol@blue-systems.com>

    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQml
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import Qt5Compat.GraphicalEffects

import org.kde.plasma.workspace.components as PW
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator
import org.kde.kirigami as Kirigami
import org.kde.kscreenlocker as ScreenLocker

import org.kde.plasma.private.sessions
import org.kde.breeze.components

Item {
    id: lockScreenUi

    readonly property bool softwareRendering: GraphicsInfo.api === GraphicsInfo.Software
    readonly property real uiScale: Math.max(0.4, (height > 0 ? height : 864) / 1080.0)
    readonly property int sizeAvatar: Math.round(66 * uiScale)
    property bool awaitingSecret: false
    property bool pendingSubmit: false
    property string _submittedPassword: ""

    function focusPasswordBox() {
        if (mainStack.currentItem && mainStack.currentItem.mainPasswordBox) {
            mainStack.currentItem.mainPasswordBox.forceActiveFocus();
        }
    }

    function handleMessage(msg) {
        if (!msg) {
            return;
        }
        if (!root.notification) {
            root.notification = msg;
        } else if (root.notification.includes(msg)) {
            root.notificationRepeated();
        } else {
            root.notification += "\n" + msg;
        }
    }

    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.Complementary

    FontLoader {
        id: fontbold
        source: "fonts/SFUIText-Semibold.otf"
    }

    Connections {
        target: authenticator
        function onFailed(kind) {
            if (kind != 0) {
                return;
            }
            lockScreenUi.awaitingSecret = false;
            lockScreenUi.pendingSubmit = false;
            submitFallbackTimer.stop();
            const msg = i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "Unlocking failed");
            lockScreenUi.handleMessage(msg);
            graceLockTimer.restart();
            notificationRemoveTimer.restart();
            rejectPasswordAnimation.start();
        }

        function onSucceeded() {
            lockScreenUi.awaitingSecret = false;
            lockScreenUi.pendingSubmit = false;
            submitFallbackTimer.stop();
            if (authenticator.hadPrompt) {
                Qt.quit();
            } else {
                mainStack.replace(null, Qt.resolvedUrl("NoPasswordUnlock.qml"),
                    {
                        userListModel: users
                    },
                    StackView.Immediate,
                );
                mainStack.forceActiveFocus();
            }
        }

        function onInfoMessageChanged() {
            lockScreenUi.handleMessage(authenticator.infoMessage);
        }

        function onErrorMessageChanged() {
            lockScreenUi.handleMessage(authenticator.errorMessage);
        }

        function onPromptChanged(msg) {
            lockScreenUi.handleMessage(authenticator.prompt);
        }

        function onPromptForSecretChanged(msg) {
            lockScreenUi.awaitingSecret = true;
            submitFallbackTimer.stop();
            if (mainStack.currentItem && mainStack.currentItem.mainPasswordBox) {
                mainStack.currentItem.showPassword = false;
                if (lockScreenUi.pendingSubmit && !graceLockTimer.running) {
                    lockScreenUi.pendingSubmit = false;
                    lockScreenUi.awaitingSecret = false;
                    lockScreenUi._submittedPassword = mainStack.currentItem.mainPasswordBox.text;
                    authenticator.respond(lockScreenUi._submittedPassword);
                } else {
                    mainStack.currentItem.mainPasswordBox.forceActiveFocus();
                }
            }
        }
    }

    SessionManagement {
        id: sessionManagement
    }

    KeyboardIndicator.KeyState {
        id: capsLockState
        key: Qt.Key_CapsLock
    }

    Connections {
        target: sessionManagement
        function onAboutToSuspend() {
            root.clearPassword();
        }
    }

    Connections {
        target: root
        function onViewVisibleChanged() {
            if (root.viewVisible) {
                if (lockScreenUi.Window.window) {
                    lockScreenUi.Window.window.requestActivate();
                }
                if (!graceLockTimer.running) {
                    authenticator.startAuthenticating();
                }
                Qt.callLater(lockScreenUi.focusPasswordBox);
            }
        }
    }

    Connections {
        target: lockScreenUi.Window.window
        function onActiveChanged() {
            if (lockScreenUi.Window.window && lockScreenUi.Window.window.active) {
                Qt.callLater(lockScreenUi.focusPasswordBox);
            }
        }
    }

    RejectPasswordAnimation {
        id: rejectPasswordAnimation
        target: mainStack.currentItem
    }

    Item {
        id: lockScreenRoot
        anchors.fill: parent

        property point passwordPillPos: Qt.point(
            Math.round((lockScreenRoot.width - Math.round(212 * lockScreenUi.uiScale)) / 2),
            Math.max(0, lockScreenRoot.height - Math.round(102 * lockScreenUi.uiScale))
        )

        function updatePasswordPillPos() {
            if (mainStack.currentItem && mainStack.currentItem.passwordInput) {
                passwordPillPos = mainStack.currentItem.passwordInput.mapToItem(lockScreenRoot, 0, 0);
            }
        }

        onWidthChanged: Qt.callLater(updatePasswordPillPos)
        onHeightChanged: Qt.callLater(updatePasswordPillPos)

        Keys.onEscapePressed: event => {
            if (inputPanel.keyboardActive) {
                inputPanel.showHide();
            }
            root.clearPassword();
            event.accepted = false;
        }
        Keys.onReturnPressed: event => {
            if (mainStack.currentItem && mainStack.currentItem.startLogin) {
                mainStack.currentItem.startLogin();
                event.accepted = true;
            }
        }
        Keys.onEnterPressed: event => {
            if (mainStack.currentItem && mainStack.currentItem.startLogin) {
                mainStack.currentItem.startLogin();
                event.accepted = true;
            }
        }

        MouseArea {
            anchors.fill: parent
            z: -1
            onPressed: {
                if (lockScreenUi.Window.window) {
                    lockScreenUi.Window.window.requestActivate();
                }
                lockScreenUi.focusPasswordBox();
            }
        }

        Timer {
            id: notificationRemoveTimer
            interval: 3000
            onTriggered: root.notification = ""
        }

        Timer {
            id: submitFallbackTimer
            interval: 400
            onTriggered: {
                if (lockScreenUi.pendingSubmit && !graceLockTimer.running && mainStack.currentItem && mainStack.currentItem.mainPasswordBox) {
                    lockScreenUi.pendingSubmit = false;
                    lockScreenUi.awaitingSecret = false;
                    lockScreenUi._submittedPassword = mainStack.currentItem.mainPasswordBox.text;
                    authenticator.respond(lockScreenUi._submittedPassword);
                }
            }
        }

        Timer {
            id: graceLockTimer
            interval: 3000
            onTriggered: {
                if (!lockScreenUi.pendingSubmit && mainStack.currentItem && mainStack.currentItem.mainPasswordBox
                        && mainStack.currentItem.mainPasswordBox.text === lockScreenUi._submittedPassword) {
                    root.clearPassword();
                }
                lockScreenUi._submittedPassword = "";
                lockScreenUi.awaitingSecret = false;
                authenticator.startAuthenticating();
                lockScreenUi.focusPasswordBox();
            }
        }

        PropertyAnimation {
            id: launchAnimation
            target: lockScreenRoot
            property: "opacity"
            from: 0
            to: 1
            duration: Kirigami.Units.veryLongDuration * 2
        }

        Component.onCompleted: {
            launchAnimation.start();
            authenticator.startAuthenticating();
            Qt.callLater(lockScreenRoot.updatePasswordPillPos);
            Qt.callLater(lockScreenUi.focusPasswordBox);
        }

        readonly property string clockColorRaw: (config.timeColor !== undefined && config.timeColor !== "") ? String(config.timeColor).trim() : "auto"
        readonly property bool isAutoClockColor: clockColorRaw.toLowerCase() === "auto"
        readonly property string clockColorHex: isAutoClockColor ? String(clockGlass.autoDateColor) : clockColorRaw
        readonly property bool isDefaultWhiteClock: clockColorHex.toLowerCase() === "#ffffff"
        readonly property int clockFrostPct: config.timeFrost !== undefined ? config.timeFrost : 14
        readonly property real clockFrostRatio: Math.max(0.0, Math.min(1.0, clockFrostPct / 100.0))
        readonly property string clockFormatMode: (config.timeFormat !== undefined && config.timeFormat !== "") ? String(config.timeFormat).trim() : "tahoe"
        readonly property int pillFrostPct: config.pillFrost !== undefined ? config.pillFrost : 35
        readonly property real pillFrostRatio: Math.max(0.0, Math.min(1.0, pillFrostPct / 100.0))

        // Apple Tahoe blurred pill backdrop behind the password field
        FastBlur {
            anchors.fill: parent
            source: wallpaper
            radius: Math.round((8 + 28 * lockScreenRoot.pillFrostRatio) * lockScreenUi.uiScale)
            visible: !lockScreenUi.softwareRendering && wallpaper !== null && wallpaper !== undefined && mainStack.currentItem && mainStack.currentItem.isLoginBlock === true
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: maskOfBlur
            }
        }

        Item {
            id: maskOfBlur
            anchors.fill: parent
            visible: false

            Rectangle {
                x: lockScreenRoot.passwordPillPos.x
                y: lockScreenRoot.passwordPillPos.y
                width: Math.round(212 * lockScreenUi.uiScale)
                height: Math.round(32 * lockScreenUi.uiScale)
                color: "#000000"
                radius: Math.round(16 * lockScreenUi.uiScale)
            }
        }

        // Top Apple Tahoe Liquid <-> Frosted Glass clock & date
        Item {
            id: identclock
            anchors.fill: parent
            visible: config.alwaysShowClock

            Item {
                id: clockBox
                height: Math.round(255 * lockScreenUi.uiScale)
                width: Math.min(parent.width, Math.max(clock.implicitWidth + Math.round(120 * lockScreenUi.uiScale), Math.round(420 * lockScreenUi.uiScale)))
                anchors.horizontalCenter: parent.horizontalCenter
                property date sharedDateTime: new Date()

                Timer {
                    interval: 1000
                    running: config.alwaysShowClock
                    repeat: true
                    triggeredOnStart: true
                    onTriggered: clockBox.sharedDateTime = new Date()
                }

                Item {
                    id: clockMaskHost
                    anchors.fill: parent
                    visible: false

                    TahoeClock {
                        id: clockMask
                        visible: true
                        ownTimer: false
                        currentDateTime: clockBox.sharedDateTime
                        uiScale: lockScreenUi.uiScale
                        timeFontStyle: config.timeFontStyle !== undefined ? config.timeFontStyle : 0
                        timeFormat: lockScreenRoot.clockFormatMode
                        timeColor: "#ffffff"
                        contentOpacity: 1.0
                        dateOpacity: 0.0
                        timeOpacity: 1.0
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                    }
                }

                LockTextGlass {
                    id: clockGlass
                    anchors.fill: parent
                    backdropSource: typeof wallpaper !== "undefined" ? wallpaper : null
                    maskSource: clockMaskHost
                    frostRatio: lockScreenRoot.clockFrostRatio
                    autoTint: lockScreenRoot.isAutoClockColor
                    tintColor: lockScreenRoot.isAutoClockColor ? "#ffffff" : lockScreenRoot.clockColorHex
                    visible: !lockScreenUi.softwareRendering && backdropSource !== null && backdropSource !== undefined
                }

                TahoeClock {
                    id: clock
                    ownTimer: false
                    currentDateTime: clockBox.sharedDateTime
                    uiScale: lockScreenUi.uiScale
                    timeFontStyle: config.timeFontStyle !== undefined ? config.timeFontStyle : 0
                    timeFormat: lockScreenRoot.clockFormatMode
                    timeColor: lockScreenRoot.clockColorHex
                    dateOpacity: clockGlass.visible
                        ? (0.88 + 0.12 * lockScreenRoot.clockFrostRatio)
                        : 0.90
                    timeOpacity: clockGlass.visible ? 0.0 : 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                }
            }
        }

        // Top-right action icons matching Apple.Tahoe style
        Row {
            id: topActions
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: Math.round(15 * lockScreenUi.uiScale)
            anchors.rightMargin: Math.round(40 * lockScreenUi.uiScale)
            spacing: Math.round(12 * lockScreenUi.uiScale)
            z: 5

            Item {
                width: Math.round(22 * lockScreenUi.uiScale)
                height: Math.round(22 * lockScreenUi.uiScale)
                visible: inputPanel.status === Loader.Ready

                Image {
                    anchors.fill: parent
                    source: inputPanel.keyboardActive ? "images/input-keyboard-virtual-hide.svg" : "images/input-keyboard-virtual-show.svg"
                    fillMode: Image.PreserveAspectFit
                    opacity: vkbdArea.containsMouse ? 1.0 : 0.85
                }

                MouseArea {
                    id: vkbdArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (mainStack.currentItem && mainStack.currentItem.mainPasswordBox) {
                            mainStack.currentItem.mainPasswordBox.forceActiveFocus();
                        }
                        inputPanel.showHide();
                    }
                }
            }

            Item {
                width: Math.max(Math.round(22 * lockScreenUi.uiScale), layoutLabel.implicitWidth + Math.round(10 * lockScreenUi.uiScale))
                height: Math.round(22 * lockScreenUi.uiScale)
                visible: keyboardLayoutSwitcher.hasMultipleKeyboardLayouts

                PW.KeyboardLayoutSwitcher {
                    id: keyboardLayoutSwitcher
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                }

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: layoutArea.containsMouse ? "#40ffffff" : "#22ffffff"
                }

                Label {
                    id: layoutLabel
                    anchors.centerIn: parent
                    text: keyboardLayoutSwitcher.layoutNames.shortName
                    color: "#eff0f1"
                    font.pixelSize: Math.round(11 * lockScreenUi.uiScale)
                    font.bold: true
                }

                MouseArea {
                    id: layoutArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: keyboardLayoutSwitcher.keyboardLayout.switchToNextLayout()
                }
            }

            Item {
                width: Math.round(22 * lockScreenUi.uiScale)
                height: Math.round(22 * lockScreenUi.uiScale)
                visible: sessionManagement.canSwitchUser

                Image {
                    anchors.fill: parent
                    source: "images/system-switch-user.svg"
                    fillMode: Image.PreserveAspectFit
                    opacity: switchArea.containsMouse ? 1.0 : 0.85
                }

                MouseArea {
                    id: switchArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sessionManagement.switchUser()
                }
            }

            Item {
                width: Math.round(22 * lockScreenUi.uiScale)
                height: Math.round(22 * lockScreenUi.uiScale)
                visible: false

                Image {
                    anchors.fill: parent
                    source: "images/system-suspend-hibernate.svg"
                    fillMode: Image.PreserveAspectFit
                    opacity: hibernateArea.containsMouse ? 1.0 : 0.85
                }

                MouseArea {
                    id: hibernateArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sessionManagement.hibernate()
                }
            }

            Item {
                width: Math.round(22 * lockScreenUi.uiScale)
                height: Math.round(22 * lockScreenUi.uiScale)
                visible: sessionManagement.canSuspend

                Image {
                    id: suspendIcon
                    anchors.fill: parent
                    source: "images/system-suspend.svg"
                    fillMode: Image.PreserveAspectFit

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: suspendIcon.source = "images/system-suspend-hover.svg"
                        onExited: suspendIcon.source = "images/system-suspend.svg"
                        onClicked: {
                            suspendIcon.source = "images/system-suspend-pressed.svg";
                            sessionManagement.suspend();
                        }
                    }
                }
            }
        }

        ListModel {
            id: users

            Component.onCompleted: {
                users.append({
                    name: kscreenlocker_userName,
                    realName: kscreenlocker_userName,
                    icon: kscreenlocker_userImage !== ""
                          ? "file://" + kscreenlocker_userImage.split("/").map(encodeURIComponent).join("/")
                          : "",
                });
            }
        }

        StackView {
            id: mainStack
            anchors {
                left: parent.left
                right: parent.right
            }
            height: lockScreenRoot.height
            focus: true

            onYChanged: Qt.callLater(lockScreenRoot.updatePasswordPillPos)

            initialItem: FocusScope {
                id: mainBlock

                readonly property bool isLoginBlock: true
                readonly property alias mainPasswordBox: passwordBox
                readonly property alias passwordInput: passwordBox
                property bool showPassword: false
                property int visibleBoundary: mapFromItem(passwordBox, 0, 0).y + passwordBox.height + Kirigami.Units.smallSpacing

                onHeightChanged: visibleBoundary = mapFromItem(passwordBox, 0, 0).y + passwordBox.height + Kirigami.Units.smallSpacing

                function startLogin() {
                    const pwd = passwordBox.text;
                    if (graceLockTimer.running) {
                        lockScreenUi.pendingSubmit = true;
                        passwordBox.forceActiveFocus();
                        return;
                    }
                    if (lockScreenUi.awaitingSecret) {
                        lockScreenUi.awaitingSecret = false;
                        lockScreenUi.pendingSubmit = false;
                        submitFallbackTimer.stop();
                        lockScreenUi._submittedPassword = pwd;
                        authenticator.respond(pwd);
                    } else {
                        lockScreenUi.pendingSubmit = true;
                        authenticator.startAuthenticating();
                        submitFallbackTimer.restart();
                    }
                    passwordBox.forceActiveFocus();
                }

                StackView.onStatusChanged: {
                    if (StackView.status === StackView.Activating) {
                        passwordBox.clear();
                        passwordBox.forceActiveFocus();
                        root.notification = "";
                        Qt.callLater(lockScreenRoot.updatePasswordPillPos);
                    }
                }

                Item {
                    id: baseOfUserDialog
                    width: Math.round(212 * lockScreenUi.uiScale)
                    height: lockScreenUi.sizeAvatar + Math.round(10 * lockScreenUi.uiScale) + usernametext.implicitHeight + Math.round(11 * lockScreenUi.uiScale) + passwordBox.height + greetingLabel.height * 2
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.round(40 * lockScreenUi.uiScale)

                    Item {
                        id: avaContainer
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: lockScreenUi.sizeAvatar
                        height: lockScreenUi.sizeAvatar

                        Rectangle {
                            id: mask
                            width: lockScreenUi.sizeAvatar
                            height: lockScreenUi.sizeAvatar
                            radius: lockScreenUi.sizeAvatar / 2
                            visible: false
                        }

                        DropShadow {
                            anchors.fill: ava
                            horizontalOffset: 0
                            verticalOffset: 0
                            radius: 15.0 * lockScreenUi.uiScale
                            samples: 15
                            color: "#50000000"
                            source: mask
                            visible: !lockScreenUi.softwareRendering
                        }

                        Image {
                            id: ava
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectCrop
                            layer.enabled: !lockScreenUi.softwareRendering
                            layer.effect: OpacityMask {
                                maskSource: mask
                            }
                            source: kscreenlocker_userImage !== ""
                                ? "file://" + kscreenlocker_userImage.split("/").map(encodeURIComponent).join("/")
                                : "images/.face.icon"
                            onStatusChanged: {
                                if (status === Image.Error && source != "images/.face.icon") {
                                    source = "images/.face.icon";
                                }
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: width / 2
                            color: "transparent"
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.28)
                        }
                    }

                    Text {
                        id: usernametext
                        anchors.top: avaContainer.bottom
                        anchors.topMargin: Math.round(10 * lockScreenUi.uiScale)
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: kscreenlocker_userName
                        font.pixelSize: Math.round(17 * lockScreenUi.uiScale)
                        font.family: fontbold.name
                        font.capitalization: Font.Capitalize
                        font.weight: Font.DemiBold
                        color: "white"
                        layer.enabled: !lockScreenUi.softwareRendering
                        layer.effect: DropShadow {
                            horizontalOffset: 1
                            verticalOffset: 1
                            radius: 10 * lockScreenUi.uiScale
                            samples: 25
                            color: "#26000000"
                        }
                    }

                    Text {
                        id: placeholderMetrics
                        text: i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:placeholder in text field", "Enter Password")
                        font.pixelSize: Math.round(12 * lockScreenUi.uiScale)
                        font.weight: Font.Medium
                        visible: false
                    }

                    TextField {
                        id: passwordBox
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: greetingLabel.height * 2
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.round(212 * lockScreenUi.uiScale)
                        height: Math.round(32 * lockScreenUi.uiScale)

                        text: PasswordSync.password
                        color: "#ffffff"
                        echoMode: mainBlock.showPassword ? TextInput.Normal : TextInput.Password
                        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                        focus: true
                        enabled: !authenticator.graceLocked
                        cursorVisible: visible
                        font.pixelSize: Math.round(12 * lockScreenUi.uiScale)
                        font.weight: Font.Medium
                        horizontalAlignment: text.length === 0 ? TextInput.AlignLeft : TextInput.AlignHCenter
                        verticalAlignment: TextInput.AlignVCenter
                        topPadding: 0
                        bottomPadding: 0
                        leftPadding: text.length === 0 ? Math.max(Math.round(14 * lockScreenUi.uiScale), (Math.round(212 * lockScreenUi.uiScale) - placeholderMetrics.implicitWidth) / 2) : Math.round(32 * lockScreenUi.uiScale)
                        rightPadding: Math.round(32 * lockScreenUi.uiScale)

                        onXChanged: Qt.callLater(lockScreenRoot.updatePasswordPillPos)
                        onYChanged: Qt.callLater(lockScreenRoot.updatePasswordPillPos)
                        onAccepted: mainBlock.startLogin()

                        Text {
                            x: passwordBox.leftPadding
                            anchors.verticalCenter: parent.verticalCenter
                            text: placeholderMetrics.text
                            color: "#99FFFFFF"
                            font.family: passwordBox.font.family
                            font.pixelSize: passwordBox.font.pixelSize
                            font.weight: Font.Medium
                            visible: passwordBox.text.length === 0
                        }

                        Connections {
                            target: root
                            function onClearPassword() {
                                passwordBox.forceActiveFocus();
                                passwordBox.text = "";
                                passwordBox.text = Qt.binding(() => PasswordSync.password);
                            }
                            function onNotificationRepeated() {
                                rejectPasswordAnimation.start();
                            }
                        }

                        Binding {
                            target: PasswordSync
                            property: "password"
                            value: passwordBox.text
                        }

                        background: Rectangle {
                            implicitWidth: Math.round(212 * lockScreenUi.uiScale)
                            implicitHeight: Math.round(32 * lockScreenUi.uiScale)
                            color: Qt.rgba(1, 1, 1, 0.10 + 0.18 * lockScreenRoot.pillFrostRatio)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.28 + 0.14 * lockScreenRoot.pillFrostRatio)
                            radius: Math.round(16 * lockScreenUi.uiScale)
                        }

                        Rectangle {
                            id: submitPillBtn
                            visible: passwordBox.text.length > 0 && !capsLockState.locked
                            width: Math.round(22 * lockScreenUi.uiScale)
                            height: width
                            radius: width / 2
                            anchors.right: parent.right
                            anchors.rightMargin: Math.round(5 * lockScreenUi.uiScale)
                            anchors.verticalCenter: parent.verticalCenter
                            color: submitPillMouse.pressed ? Qt.rgba(1, 1, 1, 0.42) : Qt.rgba(1, 1, 1, 0.28)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.36)

                            Text {
                                anchors.centerIn: parent
                                text: "→"
                                color: "#ffffff"
                                font.pixelSize: Math.round(12 * lockScreenUi.uiScale)
                                font.weight: Font.DemiBold
                            }
                            MouseArea {
                                id: submitPillMouse
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mainBlock.startLogin()
                            }
                        }

                        Image {
                            id: caps
                            width: Math.round(24 * lockScreenUi.uiScale)
                            height: Math.round(24 * lockScreenUi.uiScale)
                            opacity: capsLockState.locked ? 1 : 0
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.rightMargin: Math.round(10 * lockScreenUi.uiScale)
                            fillMode: Image.PreserveAspectFit
                            source: "images/capslock.svg"
                            sourceSize.width: Math.round(24 * lockScreenUi.uiScale)
                            sourceSize.height: Math.round(24 * lockScreenUi.uiScale)

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: 180
                                }
                            }
                        }
                    }

                    Label {
                        id: greetingLabel
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        text: {
                            const parts = [];
                            if (capsLockState.locked) {
                                parts.push(i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "Caps Lock is on"));
                            }
                            if (root.notification) {
                                parts.push(root.notification);
                            }
                            if (parts.length > 0) {
                                return parts.join(" • ");
                            }
                            return "";
                        }
                        color: root.notification ? "#ffd6d6" : "#ffffff"
                        font.pixelSize: Math.round(10 * lockScreenUi.uiScale)
                        font.bold: true
                    }

                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: -Math.round(18 * lockScreenUi.uiScale)
                        visible: (authenticator.authenticatorTypes & ScreenLocker.Authenticator.Fingerprint) || (authenticator.authenticatorTypes & ScreenLocker.Authenticator.Smartcard)
                        text: (authenticator.authenticatorTypes & ScreenLocker.Authenticator.Fingerprint)
                            ? i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:usagetip", "(or scan your fingerprint on the reader)")
                            : i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:usagetip", "(or scan your smartcard)")
                        color: "#ccffffff"
                        font.pixelSize: Math.round(10 * lockScreenUi.uiScale)
                    }
                }
            }
        }

        VirtualKeyboardLoader {
            id: inputPanel
            z: 1
            screenRoot: lockScreenRoot
            mainStack: mainStack
            mainBlock: mainStack.currentItem
            passwordField: mainStack.currentItem ? mainStack.currentItem.mainPasswordBox : null
        }

        Loader {
            z: 2
            active: root.viewVisible
            source: "LockOsd.qml"
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: Kirigami.Units.gridUnit
            }
        }
    }
}
