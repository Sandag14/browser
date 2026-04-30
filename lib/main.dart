import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

void main() {
  runApp(const BrowserApp());
}

class BrowserApp extends StatelessWidget {
  const BrowserApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Browser',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      themeMode: ThemeMode.dark,
      home: const AppShell(),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  bool _locked = true;
  bool _browserStarted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      if (!_locked) {
        setState(() => _locked = true);
      }
    }
  }

  void _onUnlocked() {
    setState(() {
      _locked = false;
      _browserStarted = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (_browserStarted) const BrowserHome(),
        if (_locked) LockScreen(onUnlocked: _onUnlocked),
      ],
    );
  }
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, this.onUnlocked});

  final VoidCallback? onUnlocked;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  static const String _pinKey = 'browser_animal_pin';
  static const int _pinLength = 6;
  // 12 жилийн амьтад: хулгана, үхэр, бар, туулай, луу, могой,
  // морь, хонь, бич, тахиа, нохой, гахай.
  static const List<String> _animals = [
    '🐭', '🐮', '🐯',
    '🐰', '🐉', '🐍',
    '🐴', '🐑', '🐵',
    '🐔', '🐶', '🐷',
  ];

  static const int _maxAttempts = 3;

  List<int>? _storedPin;
  bool _isLoading = true;
  bool _isSetupMode = false;
  bool _isConfirming = false;
  List<int> _firstPin = [];
  List<int> _input = [];
  String _message = '';
  bool _isError = false;
  int _failedAttempts = 0;

  @override
  void initState() {
    super.initState();
    _loadPin();
  }

  Future<void> _loadPin() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_pinKey);
    List<int>? pin;
    if (raw != null && raw.isNotEmpty) {
      try {
        final parsed = raw.split(',').map(int.parse).toList();
        if (parsed.length == _pinLength &&
            parsed.every((i) => i >= 0 && i < _animals.length)) {
          pin = parsed;
        }
      } catch (_) {}
    }
    if (pin == null) {
      await prefs.remove(_pinKey);
    }
    if (!mounted) return;
    setState(() {
      _storedPin = pin;
      _isSetupMode = pin == null;
      _isLoading = false;
    });
  }

  Future<void> _onAnimalPressed(int index) async {
    if (_input.length >= _pinLength) return;
    setState(() {
      _input = [..._input, index];
      _message = '';
      _isError = false;
    });
    if (_input.length == _pinLength) {
      await _onPinComplete();
    }
  }

  void _onBackspacePressed() {
    if (_input.isEmpty) return;
    setState(() {
      _input = _input.sublist(0, _input.length - 1);
    });
  }

  bool _sequencesMatch(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _onPinComplete() async {
    if (_isSetupMode) {
      if (!_isConfirming) {
        setState(() {
          _firstPin = List.of(_input);
          _isConfirming = true;
          _input = [];
          _message = 'Дүрсүүдээ дахин сонгоно уу';
          _isError = false;
        });
        return;
      }
      if (_sequencesMatch(_input, _firstPin)) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_pinKey, _input.join(','));
        if (!mounted) return;
        _enterBrowser();
        return;
      }
      setState(() {
        _firstPin = [];
        _isConfirming = false;
        _input = [];
        _message = 'Тохирохгүй байна. Дахин сонгоно уу.';
        _isError = true;
      });
      return;
    }

    if (_storedPin != null && _sequencesMatch(_input, _storedPin!)) {
      _failedAttempts = 0;
      _enterBrowser();
      return;
    }
    _failedAttempts += 1;
    if (_failedAttempts >= _maxAttempts) {
      await SystemNavigator.pop();
      return;
    }
    final remaining = _maxAttempts - _failedAttempts;
    setState(() {
      _input = [];
      _message = 'Буруу дараалал. Үлдсэн оролдлого: $remaining';
      _isError = true;
    });
  }

  void _enterBrowser() {
    final onUnlocked = widget.onUnlocked;
    if (onUnlocked != null) {
      onUnlocked();
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const BrowserHome()),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _buildPinProgress(),
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      height: 20,
                      child: Text(
                        _message,
                        style: TextStyle(
                          color: _isError
                              ? colors.error
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildAnimalGrid(),
                    const SizedBox(height: 8),
                    IconButton(
                      onPressed: _input.isEmpty ? null : _onBackspacePressed,
                      icon: const Icon(Icons.access_time),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPinProgress() {
    final colors = Theme.of(context).colorScheme;
    final progress = (_input.length / _pinLength).clamp(0.0, 1.0);
    return SizedBox(
      height: 1,
      width: double.infinity,
      child: Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: progress,
          heightFactor: 1,
          child: ColoredBox(
            color: colors.onSurface.withValues(alpha: 0.12),
          ),
        ),
      ),
    );
  }

  Widget _buildAnimalGrid() {
    const columns = 3;
    final rows = (_animals.length / columns).ceil();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        children: [
          for (var row = 0; row < rows; row++)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var col = 0; col < columns; col++)
                  if (row * columns + col < _animals.length)
                    _buildAnimalTile(row * columns + col),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildAnimalTile(int index) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Material(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _onAnimalPressed(index),
          child: SizedBox(
            width: 72,
            height: 72,
            child: Center(
              child: Text(
                _animals[index],
                style: const TextStyle(fontSize: 36),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const String _stripTargetBlankJs = '''
(function() {
  function strip(root) {
    root.querySelectorAll('a[target="_blank"]').forEach(function(a) {
      a.removeAttribute('target');
    });
  }
  strip(document);
  var observer = new MutationObserver(function(mutations) {
    for (var i = 0; i < mutations.length; i++) {
      mutations[i].addedNodes.forEach(function(node) {
        if (node.nodeType === 1) strip(node);
      });
    }
  });
  observer.observe(document.body, { childList: true, subtree: true });
})();
''';

class BrowserTab {
  BrowserTab({required this.initialUrl})
      : controller = WebViewController()
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setBackgroundColor(const Color(0xFF121212)) {
    currentUrl = initialUrl;
    title = initialUrl;
  }

  final String initialUrl;
  final WebViewController controller;
  String currentUrl = '';
  String title = '';
  bool isLoading = false;
  bool isEditMode = false;
}

const String _enableEditModeJs = '''
(function() {
  document.designMode = 'on';
  document.documentElement.style.outline = '2px dashed #4caf50';
  document.documentElement.style.outlineOffset = '-2px';
})();
''';

const String _disableEditModeJs = '''
(function() {
  document.designMode = 'off';
  document.documentElement.style.outline = '';
  document.documentElement.style.outlineOffset = '';
})();
''';

class BrowserHome extends StatefulWidget {
  const BrowserHome({super.key});

  @override
  State<BrowserHome> createState() => _BrowserHomeState();
}

class _BrowserHomeState extends State<BrowserHome> {
  static const String _homeUrl = 'https://www.google.com';
  static const String _historyKey = 'browser_history';
  static const String _lastUrlKey = 'browser_last_url';
  static const String _tabsKey = 'browser_tabs';
  static const String _activeTabKey = 'browser_active_tab';
  static const int _maxHistorySize = 200;

  final List<BrowserTab> _tabs = [];
  final TextEditingController _urlController = TextEditingController();
  final FocusNode _urlFocusNode = FocusNode();
  final Set<String> _sslAcceptedHosts = {};
  int _activeIndex = 0;
  DateTime? _lastBackPress;
  bool _headerVisible = true;
  bool _sslDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTabs = prefs.getStringList(_tabsKey) ?? <String>[];
    final savedActive = prefs.getInt(_activeTabKey) ?? 0;
    if (!mounted) return;

    if (savedTabs.isEmpty) {
      final lastUrl = prefs.getString(_lastUrlKey);
      _addTab((lastUrl == null || lastUrl.isEmpty) ? _homeUrl : lastUrl);
      return;
    }

    setState(() {
      for (final url in savedTabs) {
        _tabs.add(_createTab(url));
      }
      _activeIndex = savedActive.clamp(0, _tabs.length - 1);
      _urlController.text = _tabs[_activeIndex].currentUrl;
    });
  }

  Future<void> _saveTabs() async {
    final prefs = await SharedPreferences.getInstance();
    final urls = _tabs
        .map((t) => t.currentUrl.isEmpty ? t.initialUrl : t.currentUrl)
        .where((u) => u.isNotEmpty && u != 'about:blank')
        .toList();
    if (urls.isEmpty) {
      await prefs.remove(_tabsKey);
      await prefs.remove(_activeTabKey);
      return;
    }
    await prefs.setStringList(_tabsKey, urls);
    await prefs.setInt(_activeTabKey, _activeIndex.clamp(0, urls.length - 1));
  }

  Future<void> _saveHistoryEntry(String url, String title) async {
    if (url.isEmpty || url == 'about:blank') return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastUrlKey, url);

    final raw = prefs.getStringList(_historyKey) ?? <String>[];
    raw.removeWhere((s) {
      try {
        final m = jsonDecode(s) as Map<String, dynamic>;
        return m['url'] == url;
      } catch (_) {
        return false;
      }
    });
    raw.insert(
      0,
      jsonEncode({
        'url': url,
        'title': title,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      }),
    );
    while (raw.length > _maxHistorySize) {
      raw.removeLast();
    }
    await prefs.setStringList(_historyKey, raw);
  }

  Future<void> _openHistory() async {
    _urlFocusNode.unfocus();
    final url = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const HistoryScreen()),
    );
    if (!mounted || url == null || url.isEmpty) return;
    _activeTab.controller.loadRequest(Uri.parse(url));
  }

  @override
  void dispose() {
    _urlController.dispose();
    _urlFocusNode.dispose();
    super.dispose();
  }

  BrowserTab get _activeTab => _tabs[_activeIndex];

  BrowserTab _createTab(String url) {
    final tab = BrowserTab(initialUrl: url);
    tab.controller.setNavigationDelegate(
      NavigationDelegate(
        onPageStarted: (u) {
          setState(() {
            tab.isLoading = true;
            tab.isEditMode = false;
            tab.currentUrl = u;
            if (identical(tab, _activeTab)) {
              _urlController.text = u;
            }
          });
        },
        onPageFinished: (u) async {
          await tab.controller.runJavaScript(_stripTargetBlankJs);
          final pageTitle = await tab.controller.getTitle();
          if (!mounted) return;
          final resolvedTitle =
              (pageTitle == null || pageTitle.isEmpty) ? u : pageTitle;
          setState(() {
            tab.isLoading = false;
            tab.currentUrl = u;
            tab.title = resolvedTitle;
          });
          await _saveHistoryEntry(u, resolvedTitle);
          await _saveTabs();
        },
        onSslAuthError: (error) => _handleSslAuthError(tab, error),
        onWebResourceError: (err) {
          if (err.isForMainFrame != true) return;
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Хуудас ачаалж чадсангүй: ${err.errorType ?? ''} ${err.description}',
              ),
              duration: const Duration(seconds: 4),
            ),
          );
        },
      ),
    );
    tab.controller.loadRequest(Uri.parse(url));
    return tab;
  }

  void _addTab(String url) {
    final tab = _createTab(url);
    setState(() {
      _tabs.add(tab);
      _activeIndex = _tabs.length - 1;
      _urlController.text = url;
    });
    _saveTabs();
  }

  void _switchTab(int index) {
    setState(() {
      _activeIndex = index;
      _urlController.text = _tabs[index].currentUrl;
    });
    _saveTabs();
  }

  void _closeTab(int index) {
    if (_tabs.length == 1) {
      _tabs[0].controller.loadRequest(Uri.parse(_homeUrl));
      return;
    }
    setState(() {
      _tabs.removeAt(index);
      if (_activeIndex >= _tabs.length) {
        _activeIndex = _tabs.length - 1;
      }
      _urlController.text = _tabs[_activeIndex].currentUrl;
    });
    _saveTabs();
  }

  void _submitUrl(String input) {
    final query = input.trim();
    if (query.isEmpty) return;

    Uri target;
    final hasScheme = query.startsWith('http://') || query.startsWith('https://');
    final looksLikeDomain = query.contains('.') && !query.contains(' ');

    if (hasScheme) {
      target = Uri.parse(query);
    } else if (looksLikeDomain) {
      target = Uri.parse('https://$query');
    } else {
      target = Uri.parse(
          'https://www.google.com/search?q=${Uri.encodeQueryComponent(query)}');
    }

    _activeTab.controller.loadRequest(target);
    _urlFocusNode.unfocus();
  }

  Future<void> _goBack() async {
    if (await _activeTab.controller.canGoBack()) {
      await _activeTab.controller.goBack();
    }
  }

  Future<void> _goForward() async {
    if (await _activeTab.controller.canGoForward()) {
      await _activeTab.controller.goForward();
    }
  }

  void _reload() {
    _activeTab.controller.reload();
  }

  Future<void> _handleSslAuthError(BrowserTab tab, SslAuthError error) async {
    final host = Uri.tryParse(tab.currentUrl)?.host ?? '';
    if (host.isNotEmpty && _sslAcceptedHosts.contains(host)) {
      await error.proceed();
      return;
    }
    if (!mounted || _sslDialogOpen) {
      await error.cancel();
      return;
    }
    _sslDialogOpen = true;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('SSL гэрчилгээний алдаа'),
        content: Text(
          'Энэ сайтын аюулгүйн гэрчилгээ найдваргүй байна.\n\n'
          'Шалтгаан: ${error.platform.description}\n\n'
          'Хост: ${host.isEmpty ? tab.currentUrl : host}\n\n'
          'Үргэлжлүүлэх нь эрсдэлтэй. Хэрэв танил сайт бол л зөвшөөрнө үү.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Болих'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Үргэлжлүүлэх'),
          ),
        ],
      ),
    );
    _sslDialogOpen = false;
    if (proceed == true) {
      if (host.isNotEmpty) _sslAcceptedHosts.add(host);
      await error.proceed();
    } else {
      await error.cancel();
    }
  }

  Future<void> _toggleEditMode() async {
    final tab = _activeTab;
    final next = !tab.isEditMode;
    await tab.controller
        .runJavaScript(next ? _enableEditModeJs : _disableEditModeJs);
    if (!mounted) return;
    setState(() {
      tab.isEditMode = next;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(next
            ? 'Засварлах горим идэвхжлээ. Текст дээр дарж засна уу.'
            : 'Засварлах горим унтарлаа.'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_tabs.isEmpty) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final tab = _activeTab;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _activeTab.controller.canGoBack()) {
          await _activeTab.controller.goBack();
          return;
        }
        final now = DateTime.now();
        if (_lastBackPress != null &&
            now.difference(_lastBackPress!) < const Duration(seconds: 2)) {
          await SystemNavigator.pop();
          return;
        }
        _lastBackPress = now;
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Гарахын тулд дахин дарна уу'),
            duration: Duration(seconds: 2),
          ),
        );
      },
      child: Scaffold(
        body: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  if (_headerVisible) _buildTabBar(),
                  if (_headerVisible) _buildAddressBar(),
                  if (tab.isLoading)
                    const LinearProgressIndicator(minHeight: 2),
                  Expanded(
                    child: IndexedStack(
                      index: _activeIndex,
                      children: _tabs
                          .map((t) => WebViewWidget(controller: t.controller))
                          .toList(),
                    ),
                  ),
                ],
              ),
              if (!_headerVisible)
                Positioned(
                  top: 0,
                  right: 8,
                  child: _buildHeaderRevealHandle(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderRevealHandle() {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerHighest.withValues(alpha: 0.92),
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
      elevation: 2,
      child: InkWell(
        borderRadius:
            const BorderRadius.vertical(bottom: Radius.circular(12)),
        onTap: () => setState(() => _headerVisible = true),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Icon(Icons.unfold_more, size: 18),
        ),
      ),
    );
  }

  Widget _buildTabBar() {
    final colors = Theme.of(context).colorScheme;
    return Container(
      height: 40,
      color: colors.surfaceContainer,
      child: Row(
        children: [
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _tabs.length,
              itemBuilder: (context, index) {
                final tab = _tabs[index];
                final isActive = index == _activeIndex;
                return GestureDetector(
                  onTap: () => _switchTab(index),
                  child: Container(
                    constraints:
                        const BoxConstraints(maxWidth: 180, minWidth: 100),
                    margin:
                        const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: isActive
                          ? colors.surfaceContainerHighest
                          : colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isActive
                            ? colors.primary
                            : Colors.transparent,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            tab.title.isEmpty ? 'New Tab' : tab.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: isActive
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () => _closeTab(index),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(Icons.close, size: 14),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add, size: 20),
            tooltip: 'New tab',
            onPressed: () => _addTab(_homeUrl),
          ),
        ],
      ),
    );
  }

  Widget _buildAddressBar() {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Back',
                onPressed: _goBack,
              ),
              IconButton(
                icon: const Icon(Icons.arrow_forward),
                tooltip: 'Forward',
                onPressed: _goForward,
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'Reload',
                onPressed: _reload,
              ),
              IconButton(
                icon: Icon(
                  _activeTab.isEditMode ? Icons.edit_off : Icons.edit,
                  color: _activeTab.isEditMode ? colors.primary : null,
                ),
                tooltip: _activeTab.isEditMode
                    ? 'Засварлахыг зогсоох'
                    : 'Хуудсыг засварлах',
                onPressed: _toggleEditMode,
              ),
              IconButton(
                icon: const Icon(Icons.history),
                tooltip: 'Түүх',
                onPressed: _openHistory,
              ),
              IconButton(
                icon: const Icon(Icons.unfold_less),
                tooltip: 'Header нуух',
                onPressed: () => setState(() => _headerVisible = false),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: TextField(
              controller: _urlController,
              focusNode: _urlFocusNode,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              onSubmitted: _submitUrl,
              decoration: InputDecoration(
                hintText: 'Хайх эсвэл URL оруулах',
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 10),
                filled: true,
                fillColor: colors.surfaceContainerHigh,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                prefixIcon: const Icon(Icons.search, size: 20),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class HistoryEntry {
  HistoryEntry({
    required this.url,
    required this.title,
    required this.timestamp,
  });

  final String url;
  final String title;
  final DateTime timestamp;

  factory HistoryEntry.fromJson(Map<String, dynamic> json) {
    return HistoryEntry(
      url: (json['url'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        (json['timestamp'] as int?) ?? 0,
      ),
    );
  }
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  static const String _historyKey = 'browser_history';

  List<HistoryEntry> _entries = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_historyKey) ?? <String>[];
    final list = <HistoryEntry>[];
    for (final s in raw) {
      try {
        list.add(HistoryEntry.fromJson(jsonDecode(s) as Map<String, dynamic>));
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _entries = list;
      _loading = false;
    });
  }

  Future<void> _confirmClear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Түүхийг цэвэрлэх үү?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Үгүй'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Тийм'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_historyKey);
    if (!mounted) return;
    setState(() => _entries = []);
  }

  String _formatTime(DateTime t) {
    final now = DateTime.now();
    final diff = now.difference(t);
    if (diff.inMinutes < 1) return 'дөнгөж сая';
    if (diff.inHours < 1) return '${diff.inMinutes} мин';
    if (diff.inDays < 1) return '${diff.inHours} цаг';
    if (diff.inDays < 30) return '${diff.inDays} өдөр';
    final m = t.month.toString().padLeft(2, '0');
    final d = t.day.toString().padLeft(2, '0');
    return '${t.year}-$m-$d';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Түүх'),
        actions: [
          if (_entries.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Цэвэрлэх',
              onPressed: _confirmClear,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _entries.isEmpty
              ? const Center(child: Text('Түүх хоосон байна'))
              : ListView.separated(
                  itemCount: _entries.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final entry = _entries[index];
                    return ListTile(
                      title: Text(
                        entry.title.isEmpty ? entry.url : entry.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        entry.url,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Text(
                        _formatTime(entry.timestamp),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      onTap: () => Navigator.of(context).pop(entry.url),
                    );
                  },
                ),
    );
  }
}
