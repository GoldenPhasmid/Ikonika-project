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
    property real tabSwipeShift: 0

    function focusSearchField()
    {
        header.focusSearchField()
    }

    function swipeToNeighbourTab(step)
    {
        const keys = tabBar.tabs.map(Tab => Tab.key)
        const index = keys.indexOf(root.activeTab)
        const next = index + step

        if (index < 0 || next < 0 || next >= keys.length)
        {
            return
        }

        console.info("Swiped from the", root.activeTab, "tab to the", keys[next], "tab")
        root.tabSelected(keys[next])
    }

    color: AppTheme.colourPanel

    ColumnLayout
    {
        anchors.fill: parent
        spacing: 0

        MobileHeader
        {
            id: header

            Layout.topMargin: root.SafeArea.margins.top
            visible: root.showHeader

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

            DragHandler
            {
                id: tabSwipe

                target: null
                yAxis.enabled: false
                enabled: root.showTabBar

                onActiveTranslationChanged:
                {
                    if (tabSwipe.active)
                    {
                        root.tabSwipeShift = tabSwipe.activeTranslation.x
                    }
                }

                onActiveChanged:
                {
                    if (tabSwipe.active)
                    {
                        root.tabSwipeShift = 0

                        return
                    }

                    if (Math.abs(root.tabSwipeShift) >= contentArea.width * root.tabSwipeRatio)
                    {
                        root.swipeToNeighbourTab(root.tabSwipeShift < 0 ? 1 : -1)
                    }
                }
            }
        }

        MobileBottomTabBar
        {
            id: tabBar

            activeTab: root.activeTab
            visible: root.showTabBar
            Layout.bottomMargin: root.SafeArea.margins.bottom

            onTabSelected: function(key) { root.tabSelected(key) }
        }
    }
}
