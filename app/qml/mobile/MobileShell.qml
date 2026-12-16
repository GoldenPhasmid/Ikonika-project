import QtQuick
import QtQuick.Layouts

Rectangle
{
    id: root

    required property string activeTab
    property string headerTitle: qsTr("Ikonika")
    property bool headerTitleTappable: false
    property bool showBack: false
    property string leadingIcon: ""
    property string trailingIcon: ""
    property bool showOptions: false
    property bool showSearch: false
    property bool showSettings: false
    property bool showSearchField: false
    property bool showTabBar: true
    property bool showHeader: true
    property real contentMaximumWidth: Number.POSITIVE_INFINITY

    property alias headerStatus: header.status
    property alias searchFieldText: header.searchFieldText
    property alias searchFieldPreeditText: header.searchFieldPreeditText

    signal tabSelected(string key)
    signal backRequested()
    signal leadingActivated()
    signal trailingActivated()
    signal optionsRequested()
    signal searchRequested()
    signal settingsRequested()
    signal searchFieldAccepted()
    signal headerTitleTapped()

    default property alias content: contentArea.data

    readonly property real tabSwipeRatio: 0.2
    readonly property real tabSwipeEdgeResistance: 0.3
    readonly property real pageShift: MobileTabSwipe.pageShift(root.activeTab)
    readonly property bool pageSliding: root.pageShift !== 0

    function focusSearchField()
    {
        header.focusSearchField()
    }

    function neighbourTab(step)
    {
        const keys = tabBar.tabs.map(Tab => Tab.key)
        const index = keys.indexOf(root.activeTab)
        const next = index + step

        if (index < 0 || next < 0 || next >= keys.length)
        {
            return ""
        }

        return keys[next]
    }

    function dragTabSwipe(translation)
    {
        if (MobileTabSwipe.fromTab !== root.activeTab)
        {
            return
        }

        const step = translation < 0 ? 1 : -1
        const neighbour = root.neighbourTab(step)

        if (neighbour.length === 0)
        {
            MobileTabSwipe.toTab = ""
            MobileTabSwipe.offset = translation * root.tabSwipeEdgeResistance

            return
        }

        MobileTabSwipe.step = step
        MobileTabSwipe.toTab = neighbour
        MobileTabSwipe.offset = Math.max(-MobileTabSwipe.span, Math.min(MobileTabSwipe.span, translation))
    }

    function releaseTabSwipe(translation)
    {
        const neighbour = root.neighbourTab(translation < 0 ? 1 : -1)
        const passed = Math.abs(translation) >= contentArea.width * root.tabSwipeRatio

        if (AppMetrics.motionTransition === 0)
        {
            MobileTabSwipe.clear()

            if (passed && neighbour.length > 0)
            {
                console.info("Swiped from the", root.activeTab, "tab to the", neighbour, "tab")
                root.tabSelected(neighbour)
            }

            return
        }

        if (MobileTabSwipe.fromTab !== root.activeTab)
        {
            return
        }

        const committing = passed && MobileTabSwipe.toTab.length > 0
        const destination = committing ? -MobileTabSwipe.step * MobileTabSwipe.span : 0

        if (!committing)
        {
            console.info("Swipe on the", root.activeTab, "tab fell short, settling back")
        }

        MobileTabSwipe.committing = committing
        tabSwipeSettle.to = destination
        tabSwipeSettle.duration = Math.max(1, Math.round(AppMetrics.motionTransition
            * Math.abs(destination - MobileTabSwipe.offset) / Math.max(1, MobileTabSwipe.span)))
        tabSwipeSettle.start()
    }

    function finishTabSwipe()
    {
        const neighbour = MobileTabSwipe.toTab

        if (MobileTabSwipe.committing && root.visible)
        {
            console.info("Swiped from the", root.activeTab, "tab to the", neighbour, "tab")
            root.tabSelected(neighbour)
        }

        MobileTabSwipe.clear()
    }

    color: root.pageSliding ? "transparent" : AppTheme.colourPanel

    NumberAnimation
    {
        id: tabSwipeSettle

        target: MobileTabSwipe
        property: "offset"
        easing.type: Easing.OutCubic

        onFinished: root.finishTabSwipe()
    }

    Rectangle
    {
        x: root.pageShift
        width: root.width
        height: tabBar.visible ? tabBar.y : root.height
        visible: root.pageSliding
        color: AppTheme.colourPanel
    }

    ColumnLayout
    {
        anchors.fill: parent
        spacing: 0

        MobileHeader
        {
            id: header

            Layout.topMargin: root.SafeArea.margins.top
            visible: root.showHeader
            transform: Translate { x: root.pageShift }

            title: root.headerTitle
            showBack: root.showBack
            leadingIcon: root.leadingIcon
            trailingIcon: root.trailingIcon
            showOptions: root.showOptions
            showSearch: root.showSearch
            showSettings: root.showSettings
            showSearchField: root.showSearchField
            titleTappable: root.headerTitleTappable
            contentMaximumWidth: root.contentMaximumWidth

            onBackRequested: root.backRequested()
            onLeadingActivated: root.leadingActivated()
            onTrailingActivated: root.trailingActivated()
            onOptionsRequested: root.optionsRequested()
            onSearchRequested: root.searchRequested()
            onSettingsRequested: root.settingsRequested()
            onSearchFieldAccepted: root.searchFieldAccepted()
            onTitleTapped: root.headerTitleTapped()
        }

        Item
        {
            id: contentArea
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.maximumWidth: root.contentMaximumWidth
            Layout.alignment: Qt.AlignHCenter
            transform: Translate { x: root.pageShift }

            DragHandler
            {
                id: tabSwipe

                property real lastTranslation: 0

                target: null
                yAxis.enabled: false
                enabled: root.showTabBar && !tabSwipeSettle.running

                onActiveTranslationChanged:
                {
                    if (!tabSwipe.active)
                    {
                        return
                    }

                    tabSwipe.lastTranslation = tabSwipe.activeTranslation.x

                    if (AppMetrics.motionTransition > 0)
                    {
                        root.dragTabSwipe(tabSwipe.lastTranslation)
                    }
                }

                onActiveChanged:
                {
                    if (tabSwipe.active)
                    {
                        tabSwipe.lastTranslation = 0

                        if (AppMetrics.motionTransition > 0)
                        {
                            MobileTabSwipe.begin(root.activeTab, root.width)
                        }

                        return
                    }

                    root.releaseTabSwipe(tabSwipe.lastTranslation)
                }
            }
        }

        MobileBottomTabBar
        {
            id: tabBar

            activeTab: MobileTabSwipe.committing && MobileTabSwipe.fromTab === root.activeTab
                ? MobileTabSwipe.toTab : root.activeTab
            visible: root.showTabBar
            Layout.bottomMargin: root.SafeArea.margins.bottom

            onTabSelected: function(key) { root.tabSelected(key) }
        }
    }
}
