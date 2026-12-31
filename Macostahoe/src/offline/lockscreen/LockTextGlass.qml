import QtQuick
import QtQuick.Window

// Standalone text-shaped Liquid <-> Frosted glass effect for Lock & Login screens.
// frostRatio = 0.0 -> crisp refracting Liquid Glass
// frostRatio = 1.0 -> soft luminous Frosted Glass
Item {
    id: glass

    property Item backdropSource: null
    property Item maskSource: null
    property real frostRatio: 0.15
    property color tintColor: "#ffffff"
    property bool autoTint: false
    property color autoTintColor: "#ffffff"
    property color autoDateColor: "#ffffff"
    property bool realtimeRefraction: true

    readonly property real f: Math.max(0.0, Math.min(1.0, frostRatio))
    readonly property color effectiveTint: autoTint ? autoTintColor : tintColor
    readonly property bool isWhiteTint: effectiveTint.r > 0.94 && effectiveTint.g > 0.94 && effectiveTint.b > 0.94
    readonly property bool isLightInk: (effectiveTint.r * 0.2126 + effectiveTint.g * 0.7152 + effectiveTint.b * 0.0722) > 0.50

    // Calibrated Liquid (f=0) -> Frosted (f=1) material curves matching macOS 26 Tahoe
    readonly property real refractThickness: 24.0 - 14.0 * f
    readonly property real refractIOR: 1.70 - 0.44 * f
    readonly property real refractScale: 62.0 - 52.0 * f
    readonly property real chromaStrength: 0.12 * (1.0 - f)
    // liquidglasstext.frag scales edgeSpec by specStrength * 0.22
    readonly property real specStrength: 4.50 - 3.15 * f
    readonly property real blurRadius: f <= 0.04 ? 0.0 : (1.5 + ((f - 0.04) / 0.96) * 10.5)
    readonly property real tintAlpha: isWhiteTint ? (0.04 + 0.72 * f) : (0.10 + 0.64 * f)

    readonly property real surfaceDpr: Screen.devicePixelRatio || 1.0
    readonly property size nativeSurfaceSize: Qt.size(
        Math.max(1, Math.ceil(width * surfaceDpr)),
        Math.max(1, Math.ceil(height * surfaceDpr))
    )
    readonly property bool supersampleSurface: nativeSurfaceSize.width * nativeSurfaceSize.height <= 1048576
    readonly property size edgeTextureSize: Qt.size(
        nativeSurfaceSize.width * (supersampleSurface ? 2 : 1),
        nativeSurfaceSize.height * (supersampleSurface ? 2 : 1)
    )

    readonly property real _sdfRange: 64.0
    readonly property real _sdfBlurPx: 11.0
    readonly property real _widgetW: Math.max(1, width)
    readonly property real _widgetH: Math.max(1, height)
    readonly property vector2d _texel: Qt.vector2d(1.0 / _widgetW, 1.0 / _widgetH)
    readonly property vector2d _sizePx: Qt.vector2d(_widgetW, _widgetH)

    readonly property bool active: backdropSource !== null && maskSource !== null
        && backdropSource.width > 0 && backdropSource.height > 0
        && width > 0 && height > 0
    readonly property bool _blurActive: active && blurRadius > 0

    property real _offX: 0
    property real _offY: 0

    function updateGeometry() {
        if (!active) return;
        const p = glass.mapToItem(backdropSource, 0, 0);
        let changed = false;
        if (p.x !== _offX) { _offX = p.x; changed = true; }
        if (p.y !== _offY) { _offY = p.y; changed = true; }
        if (autoTint && (changed || !_autoSampled)) {
            sampleTimer.restart();
        }
    }

    property bool _autoSampled: false

    function sampleAutoTint() {
        if (!autoTint || !active) return;
        autoSampleSrc.scheduleUpdate();
        autoSampleSrc.grabToImage(function(result) {
            if (!result || !result.image) return;
            const img = result.image;
            const w = img.width;
            const h = img.height;
            if (w <= 0 || h <= 0) return;
            let sr = 0, sg = 0, sb = 0, count = 0;
            const yStart = Math.max(0, Math.floor(h * 0.35));
            for (let y = yStart; y < h; ++y) {
                for (let x = 0; x < w; ++x) {
                    const c = img.pixelColor(x, y);
                    sr += c.r; sg += c.g; sb += c.b;
                    count++;
                }
            }
            if (count <= 0) return;
            const r = sr / count;
            const g = sg / count;
            const b = sb / count;
            const luma = 0.2126 * r + 0.7152 * g + 0.0722 * b;
            const satR = Math.max(0.0, Math.min(1.0, luma + (r - luma) * 1.25));
            const satG = Math.max(0.0, Math.min(1.0, luma + (g - luma) * 1.25));
            const satB = Math.max(0.0, Math.min(1.0, luma + (b - luma) * 1.25));
            if (luma > 0.68) {
                autoTintColor = Qt.rgba(0.08 + 0.16 * satR, 0.11 + 0.16 * satG, 0.16 + 0.18 * satB, 1.0);
                autoDateColor = "#0f172a";
            } else {
                autoTintColor = Qt.rgba(0.58 + 0.42 * satR, 0.58 + 0.42 * satG, 0.58 + 0.42 * satB, 1.0);
                autoDateColor = "#ffffff";
            }
            _autoSampled = true;
        });
    }

    onAutoTintChanged: {
        _autoSampled = false;
        if (autoTint) sampleTimer.restart();
    }

    Timer {
        id: sampleTimer
        interval: 120
        repeat: false
        onTriggered: glass.sampleAutoTint()
    }

    onXChanged: updateGeometry()
    onYChanged: updateGeometry()
    onWidthChanged: updateGeometry()
    onHeightChanged: updateGeometry()
    onBackdropSourceChanged: updateGeometry()
    Component.onCompleted: Qt.callLater(updateGeometry)

    Timer {
        interval: 250
        repeat: true
        running: glass.active && glass.visible
        onTriggered: glass.updateGeometry()
    }

    ShaderEffectSource {
        id: maskSrc
        anchors.fill: parent
        opacity: 0
        sourceItem: glass.maskSource
        live: true
        hideSource: true
        recursive: false
        smooth: true
        textureSize: glass.edgeTextureSize
    }

    // Soft ~2px outer halo mask for subtle crisp hairline contrast over bright clouds
    ShaderEffect {
        id: rimBlurH
        anchors.fill: parent
        visible: false
        fragmentShader: Qt.resolvedUrl("shaders/blur_h.frag.qsb")
        property variant source: maskSrc
        property real radiusPx: 2.2
        property vector2d sourceSizePx: glass._sizePx
    }
    ShaderEffectSource {
        id: rimBlurHTex
        anchors.fill: parent
        opacity: 0
        sourceItem: rimBlurH
        live: true
        hideSource: true
        smooth: true
        textureSize: glass.nativeSurfaceSize
    }
    ShaderEffect {
        id: rimBlurV
        anchors.fill: parent
        visible: false
        fragmentShader: Qt.resolvedUrl("shaders/blur_v.frag.qsb")
        property variant source: rimBlurHTex
        property real radiusPx: 2.2
        property vector2d sourceSizePx: glass._sizePx
    }
    ShaderEffectSource {
        id: rimBlurTex
        anchors.fill: parent
        opacity: 0
        sourceItem: rimBlurV
        live: true
        hideSource: true
        smooth: true
        textureSize: glass.nativeSurfaceSize
    }

    ShaderEffect {
        id: maskBlurH
        anchors.fill: parent
        visible: false
        fragmentShader: Qt.resolvedUrl("shaders/blur_h.frag.qsb")
        property variant source: maskSrc
        property real radiusPx: glass._sdfBlurPx
        property vector2d sourceSizePx: glass._sizePx
    }
    ShaderEffectSource {
        id: maskBlurHTex
        anchors.fill: parent
        opacity: 0
        sourceItem: maskBlurH
        live: true
        hideSource: true
        smooth: true
        textureSize: glass.nativeSurfaceSize
    }
    ShaderEffect {
        id: maskBlurV
        anchors.fill: parent
        visible: false
        fragmentShader: Qt.resolvedUrl("shaders/blur_v.frag.qsb")
        property variant source: maskBlurHTex
        property real radiusPx: glass._sdfBlurPx
        property vector2d sourceSizePx: glass._sizePx
    }
    ShaderEffectSource {
        id: maskBlurTex
        anchors.fill: parent
        opacity: 0
        sourceItem: maskBlurV
        live: true
        hideSource: true
        smooth: true
        textureSize: glass.nativeSurfaceSize
    }

    ShaderEffect {
        id: sdfPass
        anchors.fill: parent
        visible: false
        fragmentShader: Qt.resolvedUrl("shaders/glyph_sdf.frag.qsb")
        property variant src: maskBlurTex
        property size size: Qt.size(glass._widgetW, glass._widgetH)
        property vector2d texel: glass._texel
        property real sdfRange: glass._sdfRange
        property real fastSDF: 1.0
        property real rampScale: glass._sdfBlurPx * 2.0
        property real gradStepPx: 5.5
    }
    ShaderEffectSource {
        id: sdfTexSrc
        format: ShaderEffectSource.RGBA16F
        anchors.fill: parent
        opacity: 0
        sourceItem: sdfPass
        live: true
        hideSource: true
        smooth: true
        textureSize: glass.nativeSurfaceSize
    }

    ShaderEffectSource {
        id: wallpaperTex
        anchors.fill: parent
        opacity: 0
        sourceItem: glass.backdropSource
        live: glass.realtimeRefraction
        hideSource: false
        recursive: false
        smooth: true
        mipmap: true
        textureMirroring: ShaderEffectSource.MirrorVertically
    }

    readonly property vector2d _uvOff: active
        ? Qt.vector2d(_offX / backdropSource.width, _offY / backdropSource.height)
        : Qt.vector2d(0, 0)
    readonly property vector2d _uvSc: active
        ? Qt.vector2d(width / backdropSource.width, height / backdropSource.height)
        : Qt.vector2d(1, 1)

    ShaderEffect {
        id: cropPass
        anchors.fill: parent
        visible: false
        fragmentShader: Qt.resolvedUrl("shaders/crop.frag.qsb")
        property variant source: wallpaperTex
        property vector2d uvOffset: glass._uvOff
        property vector2d uvScale: glass._uvSc
    }
    ShaderEffectSource {
        id: autoSampleSrc
        anchors.fill: parent
        opacity: 0
        sourceItem: glass.autoTint && glass.active ? cropPass : null
        live: false
        hideSource: true
        smooth: true
        textureSize: Qt.size(8, 8)
    }
    ShaderEffectSource {
        id: cropTex
        anchors.fill: parent
        opacity: 0
        sourceItem: glass._blurActive ? cropPass : null
        live: glass._blurActive && glass.realtimeRefraction
        hideSource: true
        smooth: true
    }

    // Half-res separable Gaussian blur preserves local sky/mountain tone gradients cleanly
    readonly property size _gaussHalfSize: Qt.size(
        Math.max(1, Math.round(glass._widgetW / 2)),
        Math.max(1, Math.round(glass._widgetH / 2))
    )

    ShaderEffect {
        id: gaussianDown
        anchors.fill: parent
        visible: false
        fragmentShader: Qt.resolvedUrl("shaders/kawase_down.frag.qsb")
        property variant source: cropTex
        property vector2d halfpixel: Qt.vector2d(0.5 / glass._widgetW, 0.5 / glass._widgetH)
    }
    ShaderEffectSource {
        id: gaussianDownTex
        anchors.fill: parent
        opacity: 0
        sourceItem: glass._blurActive ? gaussianDown : null
        live: glass._blurActive && glass.realtimeRefraction
        hideSource: true
        smooth: true
        textureSize: glass._gaussHalfSize
    }
    ShaderEffect {
        id: gaussianH
        anchors.fill: parent
        visible: false
        fragmentShader: Qt.resolvedUrl("shaders/blur_h.frag.qsb")
        property variant source: gaussianDownTex
        property real radiusPx: glass.blurRadius * 0.5
        property vector2d sourceSizePx: Qt.vector2d(glass._gaussHalfSize.width, glass._gaussHalfSize.height)
    }
    ShaderEffectSource {
        id: gaussianHTex
        anchors.fill: parent
        opacity: 0
        sourceItem: glass._blurActive ? gaussianH : null
        live: glass._blurActive && glass.realtimeRefraction
        hideSource: true
        smooth: true
        textureSize: glass._gaussHalfSize
    }
    ShaderEffect {
        id: gaussianV
        anchors.fill: parent
        visible: false
        fragmentShader: Qt.resolvedUrl("shaders/blur_v.frag.qsb")
        property variant source: gaussianHTex
        property real radiusPx: glass.blurRadius * 0.5
        property vector2d sourceSizePx: Qt.vector2d(glass._gaussHalfSize.width, glass._gaussHalfSize.height)
    }
    ShaderEffectSource {
        id: gaussianVTex
        anchors.fill: parent
        opacity: 0
        sourceItem: glass._blurActive ? gaussianV : null
        live: glass._blurActive && glass.realtimeRefraction
        hideSource: true
        smooth: true
        textureSize: glass._gaussHalfSize
    }

    // Subtle dark outer edge contour so clear and frosted digits separate cleanly over bright clouds
    ShaderEffect {
        id: outerOutline
        x: 0
        y: 0.5
        width: parent.width
        height: parent.height
        visible: glass.active
        opacity: 0.42 - 0.14 * glass.f
        fragmentShader: Qt.resolvedUrl("shaders/liquidglasstext.frag.qsb")
        property variant backdrop: wallpaperTex
        property variant sdfTex: sdfTexSrc
        property variant maskTex: rimBlurTex
        property size size: Qt.size(glass._widgetW, glass._widgetH)
        property real refractThickness: 0.0
        property real refractIOR: 1.0
        property real refractScale: 0.0
        property real chromaStrength: 0.0
        property real sdfRange: glass._sdfRange
        property real solidMode: 1.0
        property real fallbackMode: 0.0
        property real fallbackOpacity: 1.0
        property vector4d tint: glass.isLightInk
            ? Qt.vector4d(0.02, 0.05, 0.10, 1.0)
            : Qt.vector4d(0.95, 0.97, 1.0, 1.0)
        property real specStrength: 0.0
        property vector2d uvOffset: Qt.vector2d(0, 0)
        property vector2d uvScale: Qt.vector2d(1, 1)
    }

    ShaderEffect {
        id: glassShader
        layer.enabled: glass.supersampleSurface
        layer.textureSize: glass.edgeTextureSize
        layer.smooth: true
        layer.mipmap: true
        anchors.fill: parent
        visible: true
        fragmentShader: Qt.resolvedUrl("shaders/liquidglasstext.frag.qsb")

        property variant backdrop: glass._blurActive ? gaussianVTex : wallpaperTex
        property variant sdfTex: sdfTexSrc
        property variant maskTex: maskSrc
        property size size: Qt.size(glass._widgetW, glass._widgetH)
        property real refractThickness: glass.refractThickness
        property real refractIOR: glass.refractIOR
        property real refractScale: glass.refractScale
        property real chromaStrength: glass.chromaStrength
        property real sdfRange: glass._sdfRange
        property real solidMode: 0.0
        property real fallbackMode: glass.active ? 0.0 : 1.0
        property real fallbackOpacity: 0.65
        property vector4d tint: Qt.vector4d(glass.effectiveTint.r, glass.effectiveTint.g, glass.effectiveTint.b, glass.tintAlpha)
        property real specStrength: glass.specStrength
        property vector2d uvOffset: glass._blurActive ? Qt.vector2d(0, 0) : glass._uvOff
        property vector2d uvScale: glass._blurActive ? Qt.vector2d(1, 1) : glass._uvSc
    }
}
