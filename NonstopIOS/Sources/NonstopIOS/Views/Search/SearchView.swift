import NonstopIOSCore
import SwiftUI

// MARK: - SearchView
//
// Search interface with live suggestions and paginated results.
// Mirrors the Android `SearchTagsActivity`.

public struct SearchView: View {
    @Environment(SearchViewModel.self) private var vm
    @Environment(\.innerTubeAPI) private var api
    @Environment(SettingsStore.self) private var store
    @State private var selectedVideo: Video?
    @State private var channelDestination: ChannelDestination?
    @State private var showFilterSheet = false
    @FocusState private var isSearchFocused: Bool
    @ScaledMetric(relativeTo: .callout) private var rowIconWidth: CGFloat = 20
    #if os(iOS)
    @Environment(PlayerRouter.self) private var playerRouter
    #endif

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            searchBar
            Rectangle().fill(AppTheme.Palette.border).frame(height: AppTheme.Layout.hairline)
            if !vm.query.isEmpty {
                filterChipsRow
            }
            Group {
                #if os(tvOS)
                if vm.isLoading || !vm.results.isEmpty {
                    resultsView
                } else if vm.query.isEmpty {
                    suggestionsListView
                } else {
                    noResultsView
                }
                #else
                if isSearchFocused {
                    suggestionsListView
                } else if vm.isLoading || !vm.results.isEmpty {
                    resultsView
                } else if !vm.query.isEmpty {
                    noResultsView
                } else {
                    suggestionsListView
                }
                #endif
            }
        }
        .nightShiftPage()
        #if os(tvOS)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $selectedVideo) { video in
            PlayerView(video: video, api: api)
        }
        #elseif os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
        .navigationDestination(item: $channelDestination) { dest in
            ChannelView(channelId: dest.channelId)
        }
        .onReceive(NotificationCenter.default.publisher(for: .openChannel)) { note in
            guard let channelId = note.userInfo?["channelId"] as? String, !channelId.isEmpty else { return }
            channelDestination = ChannelDestination(channelId: channelId)
        }
        .sheet(isPresented: $showFilterSheet) {
            SearchFilterSheet(current: vm.filter) { newFilter in
                vm.applyFilter(newFilter)
            }
        }
        .task(id: vm.query) { await vm.updateSuggestions(for: vm.query) }
        .onChange(of: isSearchFocused) { _, focused in
            if focused { Task { await vm.updateSuggestions(for: vm.query) } }
        }
    }

    // MARK: - Search bar

    private var searchBar: some View {
        @Bindable var vm = vm
        return HStack(spacing: AppTheme.Space.s2) {
            Image(systemName: AppSymbol.search)
                .foregroundStyle(AppTheme.Palette.textSecondary)
            TextField(
                text: $vm.query,
                prompt: Text("Search YouTube", bundle: .module).foregroundStyle(AppTheme.Palette.textMuted)
            ) {
                Text("Search YouTube", bundle: .module)
            }
            .font(AppTheme.Typography.body)
            .foregroundStyle(AppTheme.Palette.text)
            .focused($isSearchFocused)
            .submitLabel(.search)
            .autocorrectionDisabled()
            .accessibilityIdentifier("search.bar")
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .onSubmit {
                vm.search()
                isSearchFocused = false
            }
            if !vm.query.isEmpty {
                Button {
                    vm.query = ""
                } label: {
                    Image(systemName: AppSymbol.xmarkCircle)
                        .foregroundStyle(AppTheme.Palette.textSecondary)
                        .frame(
                            minWidth: AppTheme.Layout.minimumTouchTarget, minHeight: AppTheme.Layout.minimumTouchTarget
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("search.clearButton")
            }
            Button {
                showFilterSheet = true
            } label: {
                Image(
                    systemName: vm.filter.isDefault
                        ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill"
                )
                .foregroundStyle(vm.filter.isDefault ? AppTheme.Palette.textSecondary : AppTheme.Palette.accent)
                .frame(minWidth: AppTheme.Layout.minimumTouchTarget, minHeight: AppTheme.Layout.minimumTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("search.filterButton")
        }
        .padding(.leading, AppTheme.Space.s3)
        .padding(.trailing, AppTheme.Space.s1)
        .background(AppTheme.Palette.surface, in: RoundedRectangle(cornerRadius: AppTheme.Radius.medium))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.medium)
                .stroke(AppTheme.Palette.border, lineWidth: AppTheme.Layout.hairline)
        )
        .padding(.horizontal, AppTheme.Layout.pageMargin)
        .padding(.vertical, AppTheme.Space.s2)
    }

    // MARK: - Active filter chips

    @ViewBuilder
    private var filterChipsRow: some View {
        if !vm.filter.isDefault {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppTheme.Space.s2) {
                    if vm.filter.sortOrder != .relevance {
                        FilterChip(label: LocalizedStringKey(vm.filter.sortOrder.label)) {
                            var f = vm.filter
                            f.sortOrder = .relevance
                            vm.applyFilter(f)
                        }
                    }
                    if vm.filter.uploadDate != .anytime {
                        FilterChip(label: LocalizedStringKey(vm.filter.uploadDate.label)) {
                            var f = vm.filter
                            f.uploadDate = .anytime
                            vm.applyFilter(f)
                        }
                    }
                    if vm.filter.type != .any {
                        FilterChip(label: LocalizedStringKey(vm.filter.type.label)) {
                            var f = vm.filter
                            f.type = .any
                            vm.applyFilter(f)
                        }
                    }
                    if vm.filter.duration != .any {
                        FilterChip(label: LocalizedStringKey(vm.filter.duration.label)) {
                            var f = vm.filter
                            f.duration = .any
                            vm.applyFilter(f)
                        }
                    }
                }
                .padding(.horizontal, AppTheme.Layout.pageMargin)
                .padding(.vertical, AppTheme.Space.s2)
            }
            Rectangle().fill(AppTheme.Palette.border).frame(height: AppTheme.Layout.hairline)
        }
    }

    // MARK: - Results

    private var resultsView: some View {
        let displayResults = FeedFilter.searchResults(store.settings).apply(to: vm.results)
        return ScrollView {
            if vm.isLoading && vm.results.isEmpty {
                ProgressView().tint(AppTheme.Palette.accent).frame(maxWidth: .infinity).padding(AppTheme.Space.s4)
            }
            VideoGridSection(
                videos: displayResults,
                onSelect: { video in
                    let captured = displayResults
                    Task { @MainActor in
                        await CurrentQueueStore.shared.replaceAll(with: captured)
                        let startIdx = captured.firstIndex(where: { $0.id == video.id }) ?? 0
                        let toPlay = await CurrentQueueStore.shared.videoAt(index: startIdx) ?? video
                        #if os(iOS)
                        playerRouter.open(video: toPlay, api: api)
                        #else
                        selectedVideo = toPlay
                        #endif
                    }
                },
                loadMore: vm.loadMore
            )
            if vm.isLoading && !vm.results.isEmpty {
                ProgressView().tint(AppTheme.Palette.accent).frame(maxWidth: .infinity).padding(AppTheme.Space.s4)
            }
        }
        .accessibilityIdentifier("search.results")
        #if os(iOS)
        .scrollDismissesKeyboard(.immediately)
        .contentShape(Rectangle())
        .onTapGesture { isSearchFocused = false }
        #endif
    }

    // MARK: - Suggestions list (history + recommended/live)

    private var suggestionsListView: some View {
        let suggestionsHeader = vm.query.isEmpty ? "Recommended" : "Suggestions"
        return List {
            // History section — only shown when there are matching entries
            if !vm.filteredHistory.isEmpty {
                Section(header: NightShiftSectionHeader(title: "Recent")) {
                    ForEach(vm.filteredHistory) { entry in
                        Button {
                            vm.query = entry.query
                            vm.search()
                            isSearchFocused = false
                        } label: {
                            HStack(spacing: AppTheme.Space.s3) {
                                Image(systemName: AppSymbol.clock)
                                    .foregroundStyle(AppTheme.Palette.textSecondary)
                                    .frame(width: rowIconWidth)
                                Text(entry.query)
                                    .font(AppTheme.Typography.body)
                                    .foregroundStyle(AppTheme.Palette.text)
                                Spacer()
                                #if os(iOS)
                                Button {
                                    vm.removeHistoryEntry(entry.query)
                                } label: {
                                    Image(systemName: AppSymbol.xmark)
                                        .foregroundStyle(AppTheme.Palette.textSecondary)
                                        .font(AppTheme.Typography.small)
                                        .frame(
                                            minWidth: AppTheme.Layout.minimumTouchTarget,
                                            minHeight: AppTheme.Layout.minimumTouchTarget
                                        )
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove \(entry.query) from history")
                                #endif
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("search.history.\(entry.query)")
                        .nightShiftPlainRow()
                    }
                    Button(role: .destructive) {
                        vm.clearHistory()
                    } label: {
                        Text("Clear History")
                            .font(AppTheme.Typography.body)
                            .foregroundStyle(AppTheme.Palette.danger)
                            .frame(maxWidth: .infinity, minHeight: AppTheme.Layout.minimumTouchTarget)
                    }
                    .accessibilityIdentifier("search.history.clearAll")
                    .nightShiftPlainRow()
                    #if !os(tvOS)
                    .listRowSeparator(.hidden, edges: .bottom)
                    #endif
                }
            }

            // Suggestions / Recommended section (existing behaviour)
            Section(header: NightShiftSectionHeader(title: LocalizedStringKey(suggestionsHeader))) {
                ForEach(vm.suggestions, id: \.self) { suggestion in
                    Button {
                        vm.query = suggestion
                        vm.search()
                        isSearchFocused = false
                    } label: {
                        HStack(spacing: AppTheme.Space.s3) {
                            Image(systemName: AppSymbol.search)
                                .foregroundStyle(AppTheme.Palette.textSecondary)
                                .frame(width: rowIconWidth)
                            Text(suggestion)
                                .font(AppTheme.Typography.body)
                                .foregroundStyle(AppTheme.Palette.text)
                            Spacer()
                            Button {
                                vm.query = suggestion
                            } label: {
                                Image(systemName: AppSymbol.fillSearch)
                                    .foregroundStyle(AppTheme.Palette.textSecondary)
                                    .font(AppTheme.Typography.small)
                                    .frame(
                                        minWidth: AppTheme.Layout.minimumTouchTarget,
                                        minHeight: AppTheme.Layout.minimumTouchTarget
                                    )
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text("Fill search field with \(suggestion)", bundle: .module))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .nightShiftPlainRow()
                }
            }
        }
        .listStyle(.plain)
        .nightShiftList()
        .accessibilityIdentifier("search.suggestionsContainer")
        // Tapping empty list space (outside a row) must dismiss the keyboard.
        // Task #202: the resultsView and noResultsView already had this gesture
        // but suggestionsListView (shown while keyboard is open) was missing it.
        // .contentShape(Rectangle()) makes the transparent empty space tappable.
        .contentShape(Rectangle())
        .onTapGesture { isSearchFocused = false }
    }

    private var noResultsView: some View {
        NightShiftEmptyStateView(
            symbol: AppSymbol.questionCircle,
            title: "No results for \"\(vm.query)\""
        )
        #if os(iOS)
        .contentShape(Rectangle())
        .onTapGesture { isSearchFocused = false }
        #endif
    }
}

// MARK: - FilterChip

private struct FilterChip: View {
    let label: LocalizedStringKey
    let onRemove: () -> Void

    var body: some View {
        Button(action: onRemove) {
            HStack(spacing: AppTheme.Space.s1) {
                Text(label, bundle: .module)
                    .font(AppTheme.Typography.smallStrong)
                Image(systemName: AppSymbol.xmark)
                    .font(AppTheme.Typography.small)
            }
            .padding(.horizontal, AppTheme.Space.s3)
            .frame(minHeight: AppTheme.Layout.minimumTouchTarget)
            .background(AppTheme.Palette.accentFill, in: Capsule())
            .foregroundStyle(AppTheme.Palette.onAccent)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - SearchFilterSheet

struct SearchFilterSheet: View {
    let current: SearchFilter
    let onApply: (SearchFilter) -> Void

    @State private var draft: SearchFilter
    @Environment(\.dismiss) private var dismiss

    init(current: SearchFilter, onApply: @escaping (SearchFilter) -> Void) {
        self.current = current
        self.onApply = onApply
        _draft = State(initialValue: current)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Sort by") {
                    Picker("Sort", selection: $draft.sortOrder) {
                        ForEach(SearchFilter.SortOrder.allCases, id: \.self) { order in
                            Text(LocalizedStringKey(order.label)).tag(order)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                .nightShiftRow()

                Section("Upload date") {
                    Picker("Upload date", selection: $draft.uploadDate) {
                        ForEach(SearchFilter.UploadDate.allCases, id: \.self) { date in
                            Text(LocalizedStringKey(date.label)).tag(date)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                .nightShiftRow()

                Section(String(localized: "search.filter.type", bundle: .module)) {
                    Picker(String(localized: "search.filter.type", bundle: .module), selection: $draft.type) {
                        ForEach(SearchFilter.VideoType.allCases, id: \.self) { type in
                            Text(LocalizedStringKey(type.label)).tag(type)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                .nightShiftRow()

                Section("Duration") {
                    Picker("Duration", selection: $draft.duration) {
                        ForEach(SearchFilter.Duration.allCases, id: \.self) { dur in
                            Text(LocalizedStringKey(dur.label)).tag(dur)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                .nightShiftRow()
            }
            .nightShiftList()
            .navigationTitle("Search filters")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        onApply(draft)
                        dismiss()
                    }
                }
                #if os(iOS)
                ToolbarItem(placement: .bottomBar) {
                    Button("Reset") { draft = .default }
                        .disabled(draft.isDefault)
                }
                #endif
            }
        }
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("search.filterSheet")
    }
}
