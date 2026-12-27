import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Window
import Qt5Compat.GraphicalEffects
//import QtQuick.Shapes 1.17
import org.kde.breeze.components
import "components"


Rectangle {
    id: sddmRoot
    width: 640
    height: 480
    LayoutMirroring.enabled: Qt.locale().textDirection === Qt.RightToLeft
    LayoutMirroring.childrenInherit: true
    readonly property bool softwareRendering: GraphicsInfo.api === GraphicsInfo.Software
    readonly property real uiScale: Math.max(0.4, (height > 0 ? height : 1080) / 1080.0)
    property int sizeAvatar: Math.round(80 * uiScale)
    property int longitudMasLarga: 0

    property int lastIndexUser: userModel.lastIndex
    property string lastNameUser: users.lastNameUser
    property int implicitCustomWidth: 0
    property ListModel jUser: users.usersList
    property bool firtInteraction: true
    property bool startAnimationNames: false
    TextConstants {
        id: textConstants
    }
    // hack for disable autostart QtQuick.VirtualKeyboard

    UserModel {
        id: users
    }
    function determinateNewIndex() {
        console.log(lastNameUser, lastIndexUser)
        for (var j = 0; j < qmlUserModel.count; j++) {
            if (qmlUserModel.get(j).name === lastNameUser) {
                return j
                break
            }
        }
    }

    FontLoader {
        id: fontbold
        source: "fonts/SFUIText-Semibold.otf"
    }

    Loader {
        id: inputPanel
        property bool keyboardActive: false
        source: "components/VirtualKeyboard.qml"
    }
    Connections {
        target: sddm
        function onLoginSucceeded() {
        }
        function onLoginFailed() {
            password.customPlaceholder = textConstants.loginFailed
            password.text = ""
            password.forceActiveFocus()
        }
    }

    Image {
        id: wallpaper
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        visible: true
        property int fallbackStep: 0
        source: {
            if (fallbackStep === 0 && config.background !== undefined && String(config.background).length > 0) {
                var bg = String(config.background);
                return bg.startsWith("/") ? ("file://" + bg) : bg;
            }
            if (fallbackStep <= 1) {
                return "file:///var/lib/sddm-wallpaper/current";
            }
            return "background.webp";
        }
        onStatusChanged: {
            if (status === Image.Error && fallbackStep < 2) {
                fallbackStep += 1;
            }
        }
    }



    Row {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.rightMargin: 40
        anchors.topMargin: 15

        Item {

            Image {
                id: shutdown
                height: 22
                width: 22
                source: "images/system-shutdown.svg"
                fillMode: Image.PreserveAspectFit

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: {
                        shutdown.source = "images/system-shutdown-hover.svg"
                        var component = Qt.createComponent(
                            "components/ShutdownToolTip.qml")
                        if (component.status === Component.Ready) {
                            var tooltip = component.createObject(shutdown)
                            tooltip.x = -100
                            tooltip.y = 40
                            tooltip.destroy(600)
                        }
                    }
                    onExited: {
                        shutdown.source = "images/system-shutdown.svg"
                    }
                    onClicked: {
                        shutdown.source = "images/system-shutdown-pressed.svg"
                        sddm.powerOff()
                    }
                }
            }
        }
    }

    Row {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.rightMargin: 70
        anchors.topMargin: 15

        Item {

            Image {
                id: reboot
                height: 22
                width: 22
                source: "images/system-reboot.svg"
                fillMode: Image.PreserveAspectFit

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: {
                        reboot.source = "images/system-reboot-hover.svg"
                        var component = Qt.createComponent(
                            "components/RebootToolTip.qml")
                        if (component.status === Component.Ready) {
                            var tooltip = component.createObject(reboot)
                            tooltip.x = -100
                            tooltip.y = 40
                            tooltip.destroy(600)
                        }
                    }
                    onExited: {
                        reboot.source = "images/system-reboot.svg"
                    }
                    onClicked: {
                        reboot.source = "images/system-reboot-pressed.svg"
                        sddm.reboot()
                    }
                }
            }
        }
    }
    Row {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.rightMargin: 88
        anchors.topMargin: 15

    }
    Row {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.rightMargin: 110
        anchors.topMargin: 15

        ComboBox {
            id: session
            height: 22
            width: 150
            model: sessionModel
            textRole: "name"
            displayText: ""
            currentIndex: sessionModel.lastIndex
            background: Rectangle {
                implicitWidth: parent.width
                implicitHeight: parent.height
                color: "transparent"
            }


            delegate: MenuItem {
                id: menuitems
                width: slistview.width * 4
                text: session.textRole ? (Array.isArray(session.model) ? modelData[session.textRole] : model[session.textRole]) : modelData
                highlighted: session.highlightedIndex === index
                hoverEnabled: session.hoverEnabled
                onClicked: {
                    ava.avatarStep = 0
                    session.currentIndex = index
                    slistview.currentIndex = index
                    session.popup.close()
                }
            }
            indicator: Rectangle{
                anchors.right: parent.right
                anchors.rightMargin: 9
                height: parent.height
                width: 22
                color: "transparent"
                Image{
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: width
                    fillMode: Image.PreserveAspectFit
                    source: "images/conf.svg"
                }
            }
            popup: Popup {
                width: parent.width
                height: parent.height * session.count
                implicitHeight: slistview.contentHeight
                margins: 0
                contentItem: ListView {
                    id: slistview
                    clip: true
                    anchors.fill: parent
                    model: session.model
                    spacing: 0
                    highlightFollowsCurrentItem: true
                    currentIndex: session.highlightedIndex
                    delegate: session.delegate
                }
            }

        }
    }

    FastBlur {
        anchors.fill: parent
        source: wallpaper
        radius: 32
        visible: listuser.visible ? false : true
        layer.enabled: true
        layer.effect: OpacityMask {
            maskSource: maskOfBlur
        }
    }
    Rectangle {
        id: maskOfBlur
        anchors.fill: parent
        color: "transparent"
        visible: false
        Rectangle {
            implicitWidth: 250
            implicitHeight: 32
            color: "#000"
            radius: 15
            anchors.bottom:  parent.bottom
            anchors.bottomMargin: baseOfUserDialog.anchors.bottomMargin + password.anchors.bottomMargin
            anchors.horizontalCenter: parent.horizontalCenter
        }
    }
    Item {
        id: identclock
        width: parent.width
        height: parent.height
        visible: clock.alwaysShowClock
        readonly property real frostRatio: Math.max(0.0, Math.min(1.0, clock.timeFrost / 100.0))
        readonly property bool isAutoColor: clock.timeColorRaw.toLowerCase() === "auto"
        readonly property color resolvedDateColor: isAutoColor ? clockGlass.autoDateColor : clock.explicitTimeColor
        readonly property bool isDefaultWhite: resolvedDateColor.r > 0.94 && resolvedDateColor.g > 0.94 && resolvedDateColor.b > 0.94

        Item {
            id: clockBox
            height: Math.round(300 * uiScale)
            width: Math.min(parent.width, Math.max(clock.implicitWidth + Math.round(120 * uiScale), Math.round(420 * uiScale)))
            anchors.horizontalCenter: parent.horizontalCenter
            property date sharedDateTime: new Date()

            Timer {
                interval: 1000
                running: clock.alwaysShowClock
                repeat: true
                triggeredOnStart: true
                onTriggered: clockBox.sharedDateTime = new Date()
            }

            Item {
                id: clockMaskHost
                anchors.fill: parent
                visible: false

                Clock {
                    id: clockMask
                    uiScale: sddmRoot.uiScale
                    useSharedConfig: false
                    ownTimer: false
                    currentDateTime: clockBox.sharedDateTime
                    timeFontStyle: clock.timeFontStyle
                    timeColor: "#ffffff"
                    contentOpacity: 1.0
                    dateOpacity: 0.0
                    timeOpacity: 1.0
                    visible: true
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                }
            }

            LockTextGlass {
                id: clockGlass
                anchors.fill: parent
                backdropSource: wallpaper
                maskSource: clockMaskHost
                frostRatio: identclock.frostRatio
                autoTint: identclock.isAutoColor
                tintColor: identclock.isAutoColor ? "#ffffff" : clock.explicitTimeColor
                visible: GraphicsInfo.api !== GraphicsInfo.Software && wallpaper !== null && wallpaper !== undefined
            }

            Clock {
                id: clock
                uiScale: sddmRoot.uiScale
                ownTimer: false
                currentDateTime: clockBox.sharedDateTime
                timeColor: identclock.resolvedDateColor
                dateOpacity: clockGlass.visible
                    ? (0.88 + 0.12 * identclock.frostRatio)
                    : 0.90
                timeOpacity: clockGlass.visible ? 0.0 : 0.88
                visible: true
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
            }
        }
    }


    Rectangle {
        id: baseOfUserDialog
        width: listuser.visible ? listuser.width > password.width ? listuser.width + (listuser.spacing*userModel.count) : password.width : password.width
        height: listuser.visible ? listuser.height + password.height + greetingLabel.height + password.height + password.anchors.bottomMargin + 10 : sizeAvatar + password.height + greetingLabel.height + password.height + password.anchors.bottomMargin +10
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 40
        color: "transparent"

        Column {
            id: sectionLogin
            height: parent.height
            width: parent.width

            ListView {
                id: listuser
                width: implicitCustomWidth + sizeAvatar*.9
                height: ((sizeAvatar*.9) + 10)*userModel.count
                model: jUser
                verticalLayoutDirection: ListView.BottomToTop
                anchors.left: parent.left
                anchors.leftMargin: ((parent.width/2) - (sizeAvatar*.9)/2)+5
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: usernametext.top
                anchors.bottomMargin: -10
                visible: false
                currentIndex: userModel.lastIndex

                delegate: Item {
                    height: sizeAvatar*.9
                    width: nameList.implicitWidth + height + contentFullUser.spacing
                    Row {
                        id: contentFullUser
                        height: parent.height - 10
                        width: parent.width + spacing
                        spacing: 10
                        anchors.top: parent.top
                        Rectangle {
                            id: maskByList
                            width: sizeAvatar*.9
                            height: width
                            color: "black"
                            visible: false
                            radius: height/2
                        }
                        Image {
                            id: avaList
                            source: model.icon
                            height: parent.height
                            width: height
                            fillMode: Image.PreserveAspectFit
                            layer.enabled: true
                            layer.effect: OpacityMask {
                                maskSource: maskByList
                            }

                        }

                        Text {
                            id: nameList
                            text: model.name
                            color: "white"  // Asegúrate de que el texto sea visible sobre el fondo
                            font.bold: true
                            visible: !startAnimationNames
                            font.pixelSize: 14
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    Rectangle {
                        id: resalt
                        color: "#ff991c"
                        width: parent.width/3.5
                        height: width
                        radius: width/2
                        border.color: "white"
                        border.width: width/14
                        visible: model.name === userModel.currentText
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                        Image {
                            id: palomita
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: parent.width*.6
                            height: width
                            source: "images/login.svg"
                            sourceSize: Qt.size(width, width)
                            fillMode: Image.PreserveAspectFit
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    MouseArea {
                        anchors.fill: contentFullUser
                        onClicked: {
                            listuser.visible = !listuser.visible
                            ava.visible = !ava.visible
                            users.lastNameUser = nameList.text
                        }
                    }
                    Component.onCompleted: {
                        implicitCustomWidth = nameList.implicitWidth > implicitCustomWidth ? nameList.implicitWidth : implicitCustomWidth
                    }
                }
                Behavior on opacity {  // Comportamiento animado para la opacidad
                    NumberAnimation {
                        duration: 300
                        easing.type: Easing.InOutQuad
                    }
                }

                states: [
                    State {
                        name: "visible"
                        when: listuser.visible
                        PropertyChanges {
                            target: listuser
                            opacity: 1
                        }
                    },
                    State {
                        name: "hidden"
                        when: !listuser.visible
                        PropertyChanges {
                            target: listuser
                            opacity: 0
                        }
                    }
                ]

                transitions: [
                    Transition {
                        from: "hidden"
                        to: "visible"
                        NumberAnimation {
                            target: listuser
                            property: "y"
                            duration: 300
                            easing.type: Easing.OutBounce
                            from: listuser.y + 20
                            to: listuser.y
                        }
                    },
                    Transition {
                        from: "visible"
                        to: "hidden"
                        NumberAnimation {
                            target: listuser
                            property: "y"
                            duration: 300
                            easing.type: Easing.InQuad
                            from: listuser.y
                            to: listuser.y + 20
                        }
                    }
                ]


            }



            Rectangle {
                id: mask
                width: sizeAvatar
                height: sizeAvatar
                radius: sizeAvatar/2
                visible: false
            }

            DropShadow {
                anchors.fill: ava
                width: mask.width - 4
                height: mask.height - 4
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalOffset: 0
                verticalOffset: 0
                radius: 15.0
                samples: 15
                color: "#50000000"
                source: mask
                visible: !softwareRendering && !listuser.visible
            }
            Image {
                id: ava
                width: sizeAvatar
                height: sizeAvatar
                visible: true
                fillMode: Image.PreserveAspectCrop
                anchors.horizontalCenter: parent.horizontalCenter
                property int avatarStep: 0
                property string activeUser: users.finalLoginUserName
                onActiveUserChanged: avatarStep = 0

                layer.enabled: !softwareRendering
                layer.effect: OpacityMask {
                    maskSource: mask
                }
                source: {
                    if (avatarStep === 0 && activeUser.length > 0) {
                        return "file:///var/lib/AccountsService/icons/" + activeUser;
                    }
                    if (avatarStep <= 1 && users.lastUrlAvatar && String(users.lastUrlAvatar).length > 0) {
                        return users.lastUrlAvatar;
                    }
                    return "images/.face.icon";
                }
                onStatusChanged: {
                    if (status === Image.Error && avatarStep < 2) {
                        avatarStep += 1;
                    }
                }
                MouseArea {
                    anchors.fill: ava
                    onClicked: {
                        listuser.visible = true
                        ava.visible = false
                    }
                }

            }

            Text {
                id: usernametext
                text: users.finalLoginUserName
                anchors.top: parent.top
                anchors.topMargin: listuser.visible ? listuser.height + 20 : sizeAvatar + 20
                anchors.horizontalCenter: parent.horizontalCenter
                font.pixelSize: 20
                font.family: fontbold.name
                font.capitalization: Font.Capitalize
                font.weight: Font.DemiBold
                visible: listuser.visible ? false : true
                color: "white"
                layer.enabled: !softwareRendering
                layer.effect: DropShadow {
                    horizontalOffset: 1
                    verticalOffset: 1
                    radius: 10
                    samples: 25
                    color: "#26000000"
                }
            }
            TextField {
                id: password

                property var vtext: TextInput.Password
                property string customPlaceholder: textConstants.password

                anchors.bottom: parent.bottom
                anchors.bottomMargin: greetingLabel.height*2
                height: 32
                width: 250
                color: "#fff"
                echoMode: TextInput.Password
                focus: true
                font.pixelSize: 12
                font.weight: Font.DemiBold
                horizontalAlignment: text.length === 0 ? TextInput.AlignLeft : TextInput.AlignHCenter
                verticalAlignment: TextInput.AlignVCenter
                topPadding: 0
                bottomPadding: 0
                leftPadding: text.length === 0 ? Math.max(16, (width - demo.implicitWidth)/2) : 34
                rightPadding: 34
                visible: listuser.visible ? false : true
                onTextChanged: customPlaceholder = textConstants.password

                Text {
                    id: demo
                    x: password.leftPadding
                    anchors.verticalCenter: parent.verticalCenter
                    text: password.customPlaceholder
                    color: "#66FFFFFF"
                    font.family: password.font.family
                    font.pixelSize: password.font.pixelSize
                    font.weight: Font.DemiBold
                    visible: password.text.length === 0
                }


                onAccepted: sddm.login(users.finalLoginUserName, password.text,
                                       session.currentIndex)

                background: Rectangle {

                    implicitWidth: parent.width
                    implicitHeight: parent.height
                    color: "#fff"
                    opacity: 0.2
                    radius: 15
                }

                Image {
                    id: caps
                    width: 24
                    height: 24
                    opacity: 0
                    state: keyboard.capsLock ? "activated" : ""
                    anchors.right: password.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.rightMargin: 10
                    fillMode: Image.PreserveAspectFit
                    source: "images/capslock.svg"
                    sourceSize.width: 24
                    sourceSize.height: 24

                    states: [
                        State {
                            name: "activated"
                            PropertyChanges {
                                target: caps
                                opacity: 1
                            }
                        },
                        State {
                            name: ""
                            PropertyChanges {
                                target: caps
                                opacity: 0
                            }
                        }
                    ]

                    transitions: [
                        Transition {
                            to: "activated"
                            NumberAnimation {
                                target: caps
                                property: "opacity"
                                from: 0
                                to: 1
                                duration: imageFadeIn
                            }
                        },

                        Transition {
                            to: ""
                            NumberAnimation {
                                target: caps
                                property: "opacity"
                                from: 1
                                to: 0
                                duration: imageFadeOut
                            }
                        }
                    ]
                }
            }
            Label {
                id: greetingLabel
                text: textConstants.promptPassword
                color: "#fff"
                style: Text.Normal
                visible: listuser.visible ? false : true

                styleColor: "transparent"
                font.pixelSize: 10
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                font.bold: true
            }
        }



        Keys.onPressed: {
            if (event.key === Qt.Key_Return
                || event.key === Qt.Key_Enter) {
                sddm.login(users.finalLoginUserName, password.text,
                           session.currentIndex)
                event.accepted = true
                }
        }

    }
}

