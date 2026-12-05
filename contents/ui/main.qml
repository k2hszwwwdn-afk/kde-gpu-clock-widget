import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root

    // Session-only history of graphics clock values in MHz
    property var history: []
    readonly property int maxPoints: 120
    property int currentMHz: 0

    Plasmoid.backgroundHints: plasmoid.configuration.transparentBackground
        ? PlasmaCore.Types.NoBackground
        : PlasmaCore.Types.DefaultBackground

    preferredRepresentation: fullRepresentation

    Plasma5Support.DataSource {
        id: smi
        engine: "executable"
        connectedSources: []
        onNewData: function (source, data) {
            const value = parseInt(String(data["stdout"]).trim());
            if (!isNaN(value)) {
                root.currentMHz = value;
                const h = root.history.slice();
                h.push(value);
                if (h.length > root.maxPoints)
                    h.shift();
                root.history = h;
                graph.requestPaint();
            }
            disconnectSource(source);
        }
        function poll() {
            connectSource("nvidia-smi --query-gpu=clocks.gr --format=csv,noheader,nounits");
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

        PlasmaComponents.Label {
            id: title
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: 10
            text: i18n("GPU Clock: %1 MHz", root.currentMHz)
            font.bold: true
        }

        Canvas {
            id: graph
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: title.bottom
            anchors.bottom: parent.bottom
            anchors.margins: 10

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
                const maxVal = Math.max(2000, ...data) * 1.05;
                ctx.strokeStyle = "#7b61ff";
                ctx.lineWidth = 2;
                ctx.beginPath();
                for (let i = 0; i < data.length; i++) {
                    const x = width * i / (root.maxPoints - 1);
                    const y = height - (data[i] / maxVal) * height;
                    if (i === 0)
                        ctx.moveTo(x, y);
                    else
                        ctx.lineTo(x, y);
                }
                ctx.stroke();
            }
        }
    }
}
