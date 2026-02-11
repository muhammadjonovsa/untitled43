import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart'; // Qo'shildi
import 'package:fl_chart/fl_chart.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Lokalizatsiya ma'lumotlarini initsializatsiya qilish
  await initializeDateFormatting('uz', null); // Qo'shildi

  final prefs = await SharedPreferences.getInstance();
  final isLoggedIn = prefs.getBool('isLoggedIn') ?? false;

  runApp(
    ChangeNotifierProvider(
      create: (_) => FinanceModel()..load(),
      child: MyApp(isLoggedIn: isLoggedIn),
    ),
  );
}

class MyApp extends StatelessWidget {
  final bool isLoggedIn;
  const MyApp({super.key, required this.isLoggedIn});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Moliya Hisoblagich',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF6366F1),
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        cardTheme: CardThemeData(
          elevation: 2,
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      home: isLoggedIn ? const HomePage() : const LoginPage(),
    );
  }
}

// ──────────────────────────────────────────────
//                  DATA MODEL
// ──────────────────────────────────────────────

enum TxType { income, expense }

class MoneyTx {
  final String id;
  final TxType type;
  final double amount;
  final String category;
  final DateTime date;
  final String note;

  MoneyTx({
    required this.id,
    required this.type,
    required this.amount,
    required this.category,
    required this.date,
    required this.note,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'amount': amount,
    'category': category,
    'date': date.toIso8601String(),
    'note': note,
  };

  factory MoneyTx.fromJson(Map<String, dynamic> json) => MoneyTx(
    id: json['id'] as String,
    type: json['type'] == 'income' ? TxType.income : TxType.expense,
    amount: (json['amount'] as num).toDouble(),
    category: json['category'] as String,
    date: DateTime.parse(json['date'] as String),
    note: json['note'] as String? ?? '',
  );
}

class FinanceModel extends ChangeNotifier {
  static const _storageKey = 'money_tx_list_v1';
  final List<MoneyTx> _items = [];
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);

  List<MoneyTx> get itemsForMonth => _items
      .where((e) => e.date.year == _selectedMonth.year && e.date.month == _selectedMonth.month)
      .toList()
    ..sort((a, b) => b.date.compareTo(a.date));

  DateTime get selectedMonth => _selectedMonth;

  Future<void> load() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_storageKey);
    if (raw != null) {
      final list = (jsonDecode(raw) as List<dynamic>).cast<Map<String, dynamic>>();
      _items.clear();
      _items.addAll(list.map(MoneyTx.fromJson));
      notifyListeners();
    }
  }

  Future<void> _save() async {
    final sp = await SharedPreferences.getInstance();
    final jsonList = _items.map((e) => e.toJson()).toList();
    await sp.setString(_storageKey, jsonEncode(jsonList));
  }

  void setMonth(DateTime m) {
    _selectedMonth = DateTime(m.year, m.month);
    notifyListeners();
  }

  void add(MoneyTx tx) {
    _items.add(tx);
    _save();
    notifyListeners();
  }

  void update(MoneyTx tx) {
    final index = _items.indexWhere((e) => e.id == tx.id);
    if (index != -1) {
      _items[index] = tx;
      _save();
      notifyListeners();
    }
  }

  void remove(String id) {
    _items.removeWhere((e) => e.id == id);
    _save();
    notifyListeners();
  }

  double get totalIncome => itemsForMonth.where((e) => e.type == TxType.income).fold(0.0, (p, e) => p + e.amount);

  double get totalExpense => itemsForMonth.where((e) => e.type == TxType.expense).fold(0.0, (p, e) => p + e.amount);

  double get balance => totalIncome - totalExpense;

  Map<int, double> weeklyExpense() {
    final map = {for (var i = 1; i <= 7; i++) i: 0.0};
    for (final e in itemsForMonth.where((e) => e.type == TxType.expense)) {
      final day = e.date.weekday;
      map[day] = (map[day] ?? 0) + e.amount;
    }
    return map;
  }

  Map<String, double> get categoryExpenses {
    final map = <String, double>{};
    for (final e in itemsForMonth.where((e) => e.type == TxType.expense)) {
      map.update(e.category, (v) => v + e.amount, ifAbsent: () => e.amount);
    }
    return map;
  }
}

// ──────────────────────────────────────────────
//                  LOGIN PAGE
// ──────────────────────────────────────────────

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _loginCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _isLoading = false;
  String? _error;

  Future<void> _tryLogin() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    // Hozircha parol tekshiruvi yo'q — istalgan ma'lumot bilan kiradi
    await Future.delayed(const Duration(milliseconds: 700));

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isLoggedIn', true);

    if (!mounted) return;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const HomePage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.account_balance_wallet_rounded, size: 100, color: Color(0xFF6366F1)),
                const SizedBox(height: 32),
                const Text("Moliya Hisoblagich", style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                const Text("Kirish uchun ma'lumotlarni kiriting", style: TextStyle(color: Colors.grey)),
                const SizedBox(height: 48),
                TextField(
                  controller: _loginCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Login yoki email',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.person),
                  ),
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Parol',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.lock),
                  ),
                  onSubmitted: (_) => _tryLogin(),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                ],
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton.icon(
                    icon: _isLoading
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.login),
                    label: Text(_isLoading ? "Kutilmoqda..." : "Kirish"),
                    onPressed: _isLoading ? null : _tryLogin,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _loginCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }
}

// ──────────────────────────────────────────────
//                  HOME PAGE
// ──────────────────────────────────────────────

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final titles = ['Asosiy', 'Statistika', 'Profil'];

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_selectedIndex]),
      ),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: const BoxDecoration(color: Color(0xFF6366F1)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: const [
                  CircleAvatar(
                    radius: 40,
                    backgroundColor: Colors.white,
                    child: Icon(Icons.person, size: 48, color: Color(0xFF6366F1)),
                  ),
                  SizedBox(height: 16),
                  Text("Foydalanuvchi", style: TextStyle(color: Colors.white, fontSize: 22)),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.logout, color: Colors.red),
              title: const Text("Chiqish", style: TextStyle(color: Colors.red)),
              onTap: () async {
                final prefs = await SharedPreferences.getInstance();
                await prefs.remove('isLoggedIn');
                if (!mounted) return;
                Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginPage()));
              },
            ),
          ],
        ),
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: const [
          MainContent(),
          StatisticsPage(),
          ProfilePage(),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: _selectedIndex == 0
          ? Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: const [
            AddButton(isIncome: true),
            AddButton(isIncome: false),
          ],
        ),
      )
          : null,
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) => setState(() => _selectedIndex = index),
        selectedItemColor: const Color(0xFF6366F1),
        unselectedItemColor: Colors.grey,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Asosiy'),
          BottomNavigationBarItem(icon: Icon(Icons.analytics_rounded), label: 'Statistika'),
          BottomNavigationBarItem(icon: Icon(Icons.person_rounded), label: 'Profil'),
        ],
      ),
    );
  }
}

// ──────────────────────────────────────────────
//                  MAIN CONTENT
// ──────────────────────────────────────────────

class MainContent extends StatelessWidget {
  const MainContent({super.key});

  @override
  Widget build(BuildContext context) {
    final model = context.watch<FinanceModel>();
    final dateTxt = DateFormat('dd MMMM yyyy', 'uz').format(model.selectedMonth);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(dateTxt, style: Theme.of(context).textTheme.titleLarge),
            IconButton(
              icon: const Icon(Icons.calendar_month),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: model.selectedMonth,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (picked != null) model.setMonth(picked);
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        const SummaryRow(),
        const SizedBox(height: 24),
        const WeeklyChartCard(),
        const SizedBox(height: 24),
        const TxListCard(),
        const SizedBox(height: 120),
      ],
    );
  }
}

class SummaryRow extends StatelessWidget {
  const SummaryRow({super.key});

  @override
  Widget build(BuildContext context) {
    final model = context.watch<FinanceModel>();
    final f = NumberFormat.currency(locale: 'uz', symbol: "so'm ", decimalDigits: 0);

    Widget card(String title, String value, IconData icon, Color color) {
      return Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [Icon(icon, color: color, size: 20), const SizedBox(width: 8), Text(title)]),
                const SizedBox(height: 12),
                Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        card("Balans", f.format(model.balance), Icons.account_balance_wallet_rounded, Colors.teal),
        const SizedBox(width: 1),
        card("Kirm", f.format(model.totalIncome), Icons.trending_up_rounded, Colors.blue),
        const SizedBox(width: 1),
        card("Chiqim", f.format(model.totalExpense), Icons.trending_down_rounded, Colors.red),
      ],
    );
  }
}

class WeeklyChartCard extends StatelessWidget {
  const WeeklyChartCard({super.key});

  @override
  Widget build(BuildContext context) {
    final data = context.watch<FinanceModel>().weeklyExpense();
    final double maxY = data.values.isEmpty ? 10.0 : data.values.reduce(math.max) * 1.3;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Haftalik chiqimlar", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 20),
            SizedBox(
              height: 220,
              child: BarChart(
                BarChartData(
                  maxY: maxY,
                  barGroups: List.generate(7, (i) {
                    final day = i + 1;
                    return BarChartGroupData(
                      x: day,
                      barRods: [
                        BarChartRodData(
                          toY: data[day] ?? 0,
                          color: const Color(0xFFEF4444),
                          width: 18,
                          borderRadius: BorderRadius.circular(6),
                        )
                      ],
                    );
                  }),
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 38)),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (value, meta) {
                          const days = ['Du', 'Se', 'Ch', 'Pa', 'Ju', 'Sh', 'Ya'];
                          final idx = value.toInt() - 1;
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(idx >= 0 && idx < 7 ? days[idx] : ''),
                          );
                        },
                      ),
                    ),
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  ),
                  gridData: const FlGridData(drawVerticalLine: false),
                  borderData: FlBorderData(show: false),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _categories = [
  'Umumiy',
  'Oziq-ovqat',
  'Transport',
  'Uy / Kommunal',
  'O‘yin-kulgi',
  'Salomatlik',
  'Ta’lim',
  'Kiyim',
  'Mobil/Internet',
  'Maosh',
  'Bonus',
  'Boshqa',
];

String _emojiForCategory(String c) {
  switch (c) {
    case 'Oziq-ovqat':
      return '🍎';
    case 'Transport':
      return '🚌';
    case 'Uy / Kommunal':
      return '🏠';
    case 'O‘yin-kulgi':
      return '🎮';
    case 'Salomatlik':
      return '💊';
    case 'Ta’lim':
      return '📚';
    case 'Kiyim':
      return '👕';
    case 'Mobil/Internet':
      return '📶';
    case 'Maosh':
      return '💼';
    case 'Bonus':
      return '🎁';
    default:
      return '💸';
  }
}

class TxListCard extends StatelessWidget {
  const TxListCard({super.key});

  @override
  Widget build(BuildContext context) {
    final model = context.watch<FinanceModel>();
    final items = model.itemsForMonth;
    final f = NumberFormat.currency(locale: 'uz', symbol: "so'm ", decimalDigits: 0);

    if (items.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: const [
              Icon(Icons.receipt_long_rounded, size: 64, color: Colors.grey),
              SizedBox(height: 16),
              Text("Bu oyda yozuvlar yo‘q", style: TextStyle(fontSize: 18)),
              SizedBox(height: 8),
              Text("Daromad yoki chiqim qo‘shing", style: TextStyle(color: Colors.grey)),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Text("Yozuvlar", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          ),
          const Divider(height: 1),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final tx = items[i];
              final isIncome = tx.type == TxType.income;
              return Dismissible(
                key: ValueKey(tx.id),
                background: Container(
                  color: Colors.red.shade100,
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.only(left: 20),
                  child: const Icon(Icons.delete_forever_rounded, color: Colors.red),
                ),
                onDismissed: (_) => context.read<FinanceModel>().remove(tx.id),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: isIncome ? Colors.green.shade100 : Colors.red.shade100,
                    child: Text(_emojiForCategory(tx.category)),
                  ),
                  title: Text(tx.category),
                  subtitle: Text(
                    "${DateFormat('dd MMM, HH:mm', 'uz').format(tx.date)}  •  ${tx.note.isEmpty ? '—' : tx.note}",
                  ),
                  trailing: Text(
                    (isIncome ? '+ ' : '- ') + f.format(tx.amount),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isIncome ? Colors.green.shade700 : Colors.red.shade700,
                    ),
                  ),
                  onTap: () => _showAddEditSheet(context, initial: tx),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ──────────────────────────────────────────────
//                  ADD / EDIT SHEET
// ──────────────────────────────────────────────

void _showAddEditSheet(BuildContext context, {MoneyTx? initial, bool? isIncome}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => AddEditSheet(initial: initial, isIncome: isIncome),
  );
}

class AddEditSheet extends StatefulWidget {
  final MoneyTx? initial;
  final bool? isIncome;

  const AddEditSheet({this.initial, this.isIncome, super.key});

  @override
  State<AddEditSheet> createState() => _AddEditSheetState();
}

class _AddEditSheetState extends State<AddEditSheet> {
  late TxType _type;
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  String _category = 'Umumiy';
  DateTime _date = DateTime.now();

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) {
      final tx = widget.initial!;
      _type = tx.type;
      _amountCtrl.text = tx.amount.toStringAsFixed(0);
      _noteCtrl.text = tx.note;
      _category = tx.category;
      _date = tx.date;
    } else {
      _type = (widget.isIncome ?? true) ? TxType.income : TxType.expense;
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amountText = _amountCtrl.text.trim().replaceAll(RegExp(r'\s+'), '');
    final amount = double.tryParse(amountText) ?? 0;

    if (amount <= 0) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Miqdor noto‘g‘ri kiritildi")),
      );
      return;
    }

    final tx = MoneyTx(
      id: widget.initial?.id ?? UniqueKey().toString(),
      type: _type,
      amount: amount,
      category: _category,
      date: _date,
      note: _noteCtrl.text.trim(),
    );

    final model = context.read<FinanceModel>();
    if (widget.initial == null) {
      model.add(tx);
    } else {
      model.update(tx);
    }

    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, bottomPadding + 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.initial == null ? "Yangi yozuv" : "Tahrirlash",
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                SegmentedButton<TxType>(
                  segments: const [
                    ButtonSegment(value: TxType.income, label: Text("Daromad")),
                    ButtonSegment(value: TxType.expense, label: Text("Chiqim")),
                  ],
                  selected: {_type},
                  onSelectionChanged: (set) => setState(() => _type = set.first),
                ),
              ],
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: "Miqdor (so'm)",
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.payments_rounded),
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _category,
              items: _categories
                  .map((c) => DropdownMenuItem(value: c, child: Text("${_emojiForCategory(c)}  $c")))
                  .toList(),
              onChanged: (v) => setState(() => _category = v!),
              decoration: const InputDecoration(
                labelText: "Kategoriya",
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.category_rounded),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _date,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (picked != null) {
                        setState(() {
                          _date = DateTime(picked.year, picked.month, picked.day, _date.hour, _date.minute);
                        });
                      }
                    },
                    icon: const Icon(Icons.calendar_month_rounded),
                    label: Text(DateFormat('dd.MM.yyyy').format(_date)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay.fromDateTime(_date),
                      );
                      if (picked != null) {
                        setState(() {
                          _date = DateTime(_date.year, _date.month, _date.day, picked.hour, picked.minute);
                        });
                      }
                    },
                    icon: const Icon(Icons.access_time_rounded),
                    label: Text(DateFormat('HH:mm').format(_date)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _noteCtrl,
              decoration: const InputDecoration(
                labelText: "Izoh (ixtiyoriy)",
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.note_alt_rounded),
              ),
              maxLines: 3,
            ),
            const SizedBox(height: 32),
            FilledButton.icon(
              icon: const Icon(Icons.save_rounded),
              label: Text(widget.initial == null ? "Saqlash" : "Yangilash"),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}

class AddButton extends StatelessWidget {
  final bool isIncome;
  const AddButton({required this.isIncome, super.key});

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton.extended(
      heroTag: isIncome ? 'incomeFab' : 'expenseFab',
      backgroundColor: isIncome ? Colors.green.shade700 : Colors.red.shade700,
      onPressed: () => _showAddEditSheet(context, isIncome: isIncome),
      icon: Icon(isIncome ? Icons.add_circle_outline_rounded : Icons.remove_circle_outline_rounded),
      label: Text(isIncome ? "Daromad" : "Chiqim"),
    );
  }
}

// ──────────────────────────────────────────────
//                  STATISTICS PAGE
// ──────────────────────────────────────────────

class StatisticsPage extends StatelessWidget {
  const StatisticsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final model = context.watch<FinanceModel>();
    final expensesByCat = model.categoryExpenses;
    final totalExpense = model.totalExpense;

    List<PieChartSectionData> sections = [];
    int colorIndex = 0;
    final pieColors = [
      Colors.red,
      Colors.orange,
      Colors.amber,
      Colors.blue,
      Colors.teal,
      Colors.purple,
      Colors.cyan,
      Colors.indigo,
      Colors.pink,
    ];

    for (var entry in expensesByCat.entries) {
      final percentage = totalExpense > 0 ? (entry.value / totalExpense) * 100 : 0;
      sections.add(
        PieChartSectionData(
          value: entry.value,
          title: '${percentage.toStringAsFixed(0)}%',
          color: pieColors[colorIndex % pieColors.length],
          radius: 60,
          titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      );
      colorIndex++;
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("Chiqimlar kategoriyalar bo‘yicha", style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
          const SizedBox(height: 24),
          SizedBox(
            height: 240,
            child: totalExpense > 0
                ? PieChart(PieChartData(sections: sections, centerSpaceRadius: 50))
                : const Center(child: Text("Bu oyda chiqim yo‘q")),
          ),
          const SizedBox(height: 32),
          const Text("Umumiy holat", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _StatRow("Jami daromad", model.totalIncome, Colors.green),
                  const Divider(),
                  _StatRow("Jami chiqim", model.totalExpense, Colors.red),
                  const Divider(),
                  _StatRow("Balans", model.balance, model.balance >= 0 ? Colors.teal : Colors.orange),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  final String title;
  final double value;
  final Color color;

  const _StatRow(this.title, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    final f = NumberFormat.currency(locale: 'uz', symbol: "so'm ", decimalDigits: 0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title),
          Text(
            f.format(value),
            style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 16),
          ),
        ],
      ),
    );
  }
}

// ──────────────────────────────────────────────
//                  PROFILE PAGE
// ──────────────────────────────────────────────

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircleAvatar(
              radius: 70,
              backgroundColor: Color(0xFF6366F1),
              child: Icon(Icons.person_rounded, size: 90, color: Colors.white),
            ),
            const SizedBox(height: 32),
            const Text(
              "Foydalanuvchi",
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text("Moliya hisobini boshqaruvchi", style: TextStyle(fontSize: 16, color: Colors.grey)),
            const SizedBox(height: 48),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.settings_rounded),
                    title: const Text("Sozlamalar"),
                    onTap: () {},
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.info_rounded),
                    title: const Text("Ilova haqida"),
                    onTap: () {
                      showAboutDialog(
                        context: context,
                        applicationName: "Moliya Hisoblagich",
                        applicationVersion: "1.0.0",
                        children: [const Text("Shaxsiy moliya boshqaruvi uchun oddiy ilova")],
                      );
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.logout_rounded, color: Colors.red),
                    title: const Text("Chiqish", style: TextStyle(color: Colors.red)),
                    onTap: () async {
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.remove('isLoggedIn');
                      if (!mounted) return;
                      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginPage()));
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
