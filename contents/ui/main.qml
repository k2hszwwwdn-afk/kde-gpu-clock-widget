import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root

    // Session-only history: { t: ms timestamp, gr: GPU MHz, mem: VRAM MHz, throttled: bool }
    property var history: []
    readonly property int maxPoints: 120
    readonly property int tickStep: 2000
    readonly property bool transparent: plasmoid.configuration.transparentBackground
    property var graphItem: null
    property int currentGr: 0
    property int currentMem: 0
    property bool currentThrottled: false

    Plasmoid.backgroundHints: transparent
        ? PlasmaCore.Types.NoBackground
        : PlasmaCore.Types.DefaultBackground

    function repaintGraph() {
        if (graphItem)
            graphItem.requestPaint();
    }

    function timeLabel(ms) {
        const d = new Date(ms);
        const p = n => (n < 10 ? "0" : "") + n;
        return p(d.getHours()) + ":" + p(d.getMinutes()) + ":" + p(d.getSeconds());
    }

    preferredRepresentation: fullRepresentation

    Plasma5Support.DataSource {
        id: smi
        engine: "executable"
        connectedSources: []
        onNewData: function (source, data) {
            // Output: "<gpu MHz>, <vram MHz>, <throttle bitmask hex>"
            const parts = String(data["stdout"]).trim().split(",");
            if (parts.length >= 3) {
                const gr = parseInt(parts[0]);
                const mem = parseInt(parts[1]);
                const throttled = parseInt(parts[2], 16) !== 0;
                if (!isNaN(gr) && !isNaN(mem)) {
                    root.currentGr = gr;
                    root.currentMem = mem;
                    root.currentThrottled = throttled;
                    const h = root.history.slice();
                    h.push({ t: Date.now(), gr: gr, mem: mem, throttled: throttled });
                    if (h.length > root.maxPoints)
                        h.shift();
                    root.history = h;
                    root.repaintGraph();
                }
            }
            disconnectSource(source);
        }
        function poll() {
            connectSource("nvidia-smi --query-gpu=clocks.gr,clocks.mem,clocks_throttle_reasons.active --format=csv,noheader,nounits");
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: smi.poll()
    }

    fullRepresentation: Item {
        implicitWidth: 420
        implicitHeight: 260

        // Dark backing like the app; only drawn when transparency is off
        Rectangle {
            anchors.fill: parent
            visible: !root.transparent
            color: "#1c1c1e"
            radius: 6
        }

        Column {
            id: legend
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: 12
            spacing: 2

            PlasmaComponents.Label {
                text: i18n("<font color='#4f5bff'>■</font> Clockspeed (GPU): %1 MHz", root.currentGr)
                textFormat: Text.RichText
                color: root.transparent ? "#ffffff" : "#dddddd"
                style: root.transparent ? Text.Outline : Text.Normal
                styleColor: "#000000"
            }
            PlasmaComponents.Label {
                text: i18n("<font color='#4caf50'>■</font> Clockspeed (VRAM): %1 MHz", root.currentMem)
                textFormat: Text.RichText
                color: root.transparent ? "#ffffff" : "#dddddd"
                style: root.transparent ? Text.Outline : Text.Normal
                styleColor: "#000000"
            }
            PlasmaComponents.Label {
                text: i18n("<font color='#9e9e9e'>■</font> Throttling: %1", root.currentThrottled ? i18n("SW_POWER_CAP") : i18n("None"))
                textFormat: Text.RichText
                color: root.transparent ? "#ffffff" : "#dddddd"
                style: root.transparent ? Text.Outline : Text.Normal
                styleColor: "#000000"
            }
        }

        Canvas {
            id: graph
            readonly property real leftPad: 84
            readonly property real topPad: 10
            readonly property real bottomPad: 24
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: legend.bottom
            anchors.bottom: parent.bottom
            anchors.topMargin: 6
            anchors.rightMargin: 14
            anchors.bottomMargin: 4
            Component.onCompleted: root.graphItem = graph

            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.font = "11px sans-serif";
                ctx.textBaseline = "middle";
                ctx.fillStyle = root.transparent ? "#ffffff" : "#dddddd";
                if (root.transparent) {
                    ctx.shadowColor = "rgba(0,0,0,0.9)";
                    ctx.shadowBlur = 3;
                }

                const plotW = width - leftPad;
                const plotH = height - topPad - bottomPad;
                const data = root.history;

                let maxVal = root.tickStep;
                for (let i = 0; i < data.length; i++)
                    maxVal = Math.max(maxVal, data[i].gr, data[i].mem);
                const top = Math.ceil(maxVal / root.tickStep) * root.tickStep;
                const yAt = v => topPad + plotH - (v / top) * plotH;

                // Horizontal MHz labels; gridlines only when not transparent
                ctx.textAlign = "left";
                for (let v = 0; v <= top; v += root.tickStep) {
                    const y = yAt(v);
                    if (!root.transparent) {
                        ctx.strokeStyle = "rgba(255,255,255,0.15)";
                        ctx.lineWidth = 1;
                        ctx.beginPath();
                        ctx.moveTo(leftPad, y);
                        ctx.lineTo(width, y);
                        ctx.stroke();
                    }
                    ctx.fillText(v + "MHz", 12, y);
                }

                if (data.length < 2)
                    return;

                const xAt = i => leftPad + plotW * i / (root.maxPoints - 1);

                // Throttle shading only when not transparent
                if (!root.transparent) {
                    const step = plotW / (root.maxPoints - 1);
                    ctx.fillStyle = "rgba(160,160,160,0.35)";
                    for (let i = 0; i < data.length; i++) {
                        if (data[i].throttled)
                            ctx.fillRect(xAt(i) - step / 2, topPad, step, plotH);
                    }
                }

                function drawLine(key, color) {
                    ctx.strokeStyle = color;
                    ctx.lineWidth = 2;
                    ctx.beginPath();
                    for (let i = 0; i < data.length; i++) {
                        const y = yAt(data[i][key]);
                        if (i === 0)
                            ctx.moveTo(xAt(i), y);
                        else
                            ctx.lineTo(xAt(i), y);
                    }
                    ctx.stroke();
                }

                drawLine("mem", "#4caf50");
                drawLine("gr", "#4f5bff");

                // Time labels along the bottom: start, middle, latest
                ctx.fillStyle = root.transparent ? "#ffffff" : "#dddddd";
                ctx.textBaseline = "top";
                const last = data.length - 1;
                const mid = Math.floor(last / 2);
                ctx.textAlign = "left";
                ctx.fillText(root.timeLabel(data[0].t), 12, plotH + topPad + 6);
                ctx.textAlign = "center";
                if (xAt(mid) - leftPad > 80)
                    ctx.fillText(root.timeLabel(data[mid].t), xAt(mid), plotH + topPad + 6);
                ctx.textAlign = "center";
                ctx.fillText(root.timeLabel(data[last].t), Math.min(xAt(last), width - 30), plotH + topPad + 6);
            }
        }
    }
}
