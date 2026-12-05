import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root

    // Session-only history: { gr: GPU MHz, mem: VRAM MHz, throttled: bool }
    property var history: []
    readonly property int maxPoints: 120
    property var graphItem: null
    property int currentGr: 0
    property int currentMem: 0
    property bool currentThrottled: false

    Plasmoid.backgroundHints: plasmoid.configuration.transparentBackground
        ? PlasmaCore.Types.NoBackground
        : PlasmaCore.Types.DefaultBackground

    function repaintGraph() {
        if (graphItem)
            graphItem.requestPaint();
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
                    h.push({ gr: gr, mem: mem, throttled: throttled });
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
        implicitWidth: 320
        implicitHeight: 200

        Rectangle {
            anchors.fill: parent
            color: plasmoid.configuration.transparentBackground ? "transparent" : "#1e1e1e"
            radius: 6
        }

        Column {
            id: legend
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: 10
            spacing: 2

            PlasmaComponents.Label {
                text: i18n("<font color='#7b61ff'>■</font> Clockspeed (GPU): %1 MHz", root.currentGr)
                textFormat: Text.RichText
            }
            PlasmaComponents.Label {
                text: i18n("<font color='#4caf50'>■</font> Clockspeed (VRAM): %1 MHz", root.currentMem)
                textFormat: Text.RichText
            }
            PlasmaComponents.Label {
                text: i18n("<font color='#888888'>■</font> Throttling: %1", root.currentThrottled ? i18n("SW_POWER_CAP") : i18n("None"))
                textFormat: Text.RichText
            }
        }

        Canvas {
            id: graph
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: legend.bottom
            anchors.bottom: parent.bottom
            anchors.margins: 10
            Component.onCompleted: root.graphItem = graph

            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.strokeStyle = "rgba(255,255,255,0.15)";
                ctx.lineWidth = 1;
                for (let i = 1; i < 4; i++) {
                    const y = height * i / 4;
                    ctx.beginPath();
                    ctx.moveTo(0, y);
                    ctx.lineTo(width, y);
                    ctx.stroke();
                }

                const data = root.history;
                if (data.length < 2)
                    return;

                const step = width / (root.maxPoints - 1);

                // Shade every sample where throttling was active
                ctx.fillStyle = "rgba(160,160,160,0.35)";
                for (let i = 0; i < data.length; i++) {
                    if (data[i].throttled)
                        ctx.fillRect(width * i / (root.maxPoints - 1) - step / 2, 0, step, height);
                }

                let maxVal = 2000;
                for (let i = 0; i < data.length; i++)
                    maxVal = Math.max(maxVal, data[i].gr, data[i].mem);
                maxVal *= 1.05;

                function drawLine(key, color) {
                    ctx.strokeStyle = color;
                    ctx.lineWidth = 2;
                    ctx.beginPath();
                    for (let i = 0; i < data.length; i++) {
                        const x = width * i / (root.maxPoints - 1);
                        const y = height - (data[i][key] / maxVal) * height;
                        if (i === 0)
                            ctx.moveTo(x, y);
                        else
                            ctx.lineTo(x, y);
                    }
                    ctx.stroke();
                }

                drawLine("mem", "#4caf50");
                drawLine("gr", "#7b61ff");
            }
        }
    }
}
