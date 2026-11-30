import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../WordRange.js" as Words

Item
{
    id: root

    required property DictionaryController contextLookup

    property string foreignText: ""
    property string translationText: ""
    property string foreignCode: ""
    property string nativeCode: ""
    property bool foreignPending: false
    property bool translationPending: false

    property bool touchSelecting: false
    property int touchAnchorStart: 0
    property int touchAnchorEnd: 0

    signal wordPicked(string word, string sentence, rect wordRect)
    signal speakRequested()
    signal scrolled()

    function clearSelection()
    {
        foreignEdit.deselect()
    }

    function pick()
    {
        const text = foreignEdit.text
        const first = Words.wordRange(text, foreignEdit.selectionStart)
        const last = Words.wordRange(text, foreignEdit.selectionEnd - 1)
        let start = first !== null ? first.start : foreignEdit.selectionStart
        let end = last !== null ? last.end : foreignEdit.selectionEnd

        while (start < end && !Words.isWordCharacter(text.charAt(start)))
        {
            ++start
        }

        while (end > start && !Words.isWordCharacter(text.charAt(end - 1)))
        {
            --end
        }

        if (start >= end)
        {
            foreignEdit.deselect()

            return
        }

        foreignEdit.select(start, end)

        const head = foreignEdit.positionToRectangle(start)
        const tail = foreignEdit.positionToRectangle(end)
        const singleLine = head.y === tail.y
        const left = singleLine ? head.x : 0
        const right = singleLine ? tail.x : foreignEdit.width
        const bounds = foreignEdit.mapToItem(null, left, head.y, right - left, tail.y + tail.height - head.y)

        console.info("Words: learner picked", end - start, "characters of the searched text to translate")
        root.wordPicked(text.substring(start, end), root.contextLookup.sentenceAt(text, start), bounds)
    }

    function characterAt(x, y)
    {
        const index = foreignEdit.positionAt(x, y)
        const caret = foreignEdit.positionToRectangle(index)

        return index > 0 && (caret.x > x || caret.y > y) ? index - 1 : index
    }

    function wordAt(x, y)
    {
        return Words.wordRange(foreignEdit.text, root.characterAt(x, y))
    }

    onForeignTextChanged: foreignEdit.deselect()

    DesktopPage
    {
        id: page

        anchors.fill: parent
        interactive: !root.touchSelecting
        maximumWidth: AppMetrics.contentWidthNarrow
        spacing: AppMetrics.gapMedium

        onContentYChanged: root.scrolled()

        RowLayout
        {
            Layout.fillWidth: true
            spacing: AppMetrics.gapCompact

            DesktopSectionLabel
            {
                text: root.foreignCode
            }

            DesktopDivider
            {
                Layout.alignment: Qt.AlignVCenter
            }

            DesktopSpeakButton
            {
                objectName: "words_phrase_listen"

                enabled: !root.foreignPending && root.foreignText.length > 0
                focusPolicy: Qt.NoFocus
                iconColour: AppTheme.colourMuted
                text: qsTr("Listen")

                onSpeakRequested: root.speakRequested()
            }
        }

        TextEdit
        {
            id: foreignEdit

            objectName: "words_phrase_foreign"

            Layout.fillWidth: true

            text: root.foreignPending ? qsTr("Translating...") : root.foreignText
            color: root.foreignPending ? AppTheme.colourMuted : AppTheme.colourText
            font.pixelSize: AppMetrics.fontLead
            font.family: AppMetrics.fontFamily
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            readOnly: true
            activeFocusOnPress: false
            selectByMouse: !root.foreignPending
            persistentSelection: true
            cursorVisible: false
            selectionColor: AppTheme.colourAccent
            selectedTextColor: AppTheme.colourAccentText

            Accessible.role: Accessible.Paragraph
            Accessible.name: root.foreignText

            HoverHandler
            {
                cursorShape: Qt.IBeamCursor
            }

            PointHandler
            {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.Stylus
                acceptedButtons: Qt.LeftButton
                enabled: !root.foreignPending

                onActiveChanged:
                {
                    if (active)
                    {
                        return
                    }

                    Qt.callLater(function()
                    {
                        if (foreignEdit.selectedText.trim().length > 0)
                        {
                            root.pick()
                        }
                    })
                }
            }

            TapHandler
            {
                acceptedDevices: PointerDevice.TouchScreen
                longPressThreshold: 0.4
                enabled: !root.foreignPending

                onTapped: function(eventPoint)
                {
                    Qt.inputMethod.hide()

                    const range = root.wordAt(eventPoint.position.x, eventPoint.position.y)

                    if (range === null)
                    {
                        foreignEdit.deselect()

                        return
                    }

                    foreignEdit.select(range.start, range.end)
                    root.pick()
                }

                onLongPressed:
                {
                    const range = root.wordAt(touchTracker.point.position.x, touchTracker.point.position.y)

                    if (range === null)
                    {
                        return
                    }

                    console.info("Words: learner started a touch selection in the searched text")

                    Qt.inputMethod.hide()

                    root.touchSelecting = true
                    root.touchAnchorStart = range.start
                    root.touchAnchorEnd = range.end
                    foreignEdit.select(range.start, range.end)
                }
            }

            PointHandler
            {
                id: touchTracker

                acceptedDevices: PointerDevice.TouchScreen
                enabled: !root.foreignPending

                readonly property point livePoint: touchTracker.point.position

                onLivePointChanged:
                {
                    if (!root.touchSelecting)
                    {
                        return
                    }

                    const index = root.characterAt(touchTracker.livePoint.x, touchTracker.livePoint.y)
                    const range = Words.wordRange(foreignEdit.text, index) || { start: index, end: index }

                    foreignEdit.select(Math.min(root.touchAnchorStart, range.start), Math.max(root.touchAnchorEnd, range.end))
                }

                onActiveChanged:
                {
                    if (touchTracker.active || !root.touchSelecting)
                    {
                        return
                    }

                    root.touchSelecting = false

                    if (foreignEdit.selectedText.trim().length > 0)
                    {
                        root.pick()
                    }
                }
            }
        }

        RowLayout
        {
            Layout.fillWidth: true
            Layout.topMargin: AppMetrics.gapLarge
            spacing: AppMetrics.gapCompact

            DesktopSectionLabel
            {
                text: root.nativeCode
            }

            DesktopDivider
            {
                Layout.alignment: Qt.AlignVCenter
            }
        }

        TextEdit
        {
            objectName: "words_phrase_translation"

            Layout.fillWidth: true

            text: root.translationPending ? qsTr("Translating...") : root.translationText
            color: root.translationPending ? AppTheme.colourMuted : AppTheme.colourSubtle
            font.pixelSize: AppMetrics.fontLead
            font.family: AppMetrics.fontFamily
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            readOnly: true
            activeFocusOnPress: false
            selectByMouse: !root.translationPending
            cursorVisible: false
            selectionColor: AppTheme.colourAccent
            selectedTextColor: AppTheme.colourAccentText

            Accessible.role: Accessible.Paragraph
            Accessible.name: root.translationText

            HoverHandler
            {
                cursorShape: Qt.IBeamCursor
            }
        }
    }
}
