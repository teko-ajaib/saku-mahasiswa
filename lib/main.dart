import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'db_helper.dart';
import 'currency_service.dart';
import 'gemini_service.dart';

void main() {
  runApp(const SakuMhsApp());
}

String formatRupiah(double value) {
  final isNegative = value < 0;
  final digits = value.abs().toStringAsFixed(0);
  final buffer = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return '${isNegative ? '-' : ''}Rp $buffer';
}

class SakuMhsApp extends StatelessWidget {
  const SakuMhsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SakuMhs',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.teal,
        useMaterial3: true,
      ),
      home: const MainPage(),
    );
  }
}

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  int _currentIndex = 0;
  List<TransactionModel> _transactions = [];
  List<CategoryModel> _categories = [];
  double _budgetLimit = 1500000;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    final prefs = await SharedPreferences.getInstance();
    final txs = await DbHelper.instance.getAllTransactions();
    final cats = await DbHelper.instance.getAllCategories();
    setState(() {
      _budgetLimit = prefs.getDouble('budget_limit') ?? 1500000;
      _transactions = txs;
      _categories = cats;
    });
  }

  double get _totalIncome => _transactions
      .where((t) => t.type == 'masuk')
      .fold(0.0, (sum, t) => sum + t.amount);

  double get _totalExpense => _transactions
      .where((t) => t.type == 'keluar')
      .fold(0.0, (sum, t) => sum + t.amount);

  Map<String, double> get _expenseByCategory {
    final map = <String, double>{};
    for (final t in _transactions.where((e) => e.type == 'keluar')) {
      map[t.category] = (map[t.category] ?? 0) + t.amount;
    }
    return map;
  }

  Future<void> _updateBudgetLimit() async {
    final controller =
        TextEditingController(text: _budgetLimit.toStringAsFixed(0));
    final result = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Atur Limit Anggaran Bulanan'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Batas Pengeluaran (Rp)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            onPressed: () {
              final val = double.tryParse(controller.text.trim());
              if (val != null && val > 0) Navigator.pop(ctx, val);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    if (result != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('budget_limit', result);
      setState(() => _budgetLimit = result);
    }
  }

  // Form Tambah / Edit Transaksi + Kategori Kustom + Konversi USD -> IDR Langsung
  void _openTransactionForm({TransactionModel? existingTx}) {
    final isEdit = existingTx != null;
    final titleCtrl = TextEditingController(text: existingTx?.title ?? '');
    final amountCtrl = TextEditingController(
      text: existingTx != null ? existingTx.amount.toStringAsFixed(0) : '',
    );
    String type = existingTx?.type ?? 'keluar';
    String currency = 'IDR';
    double? usdRate;
    String? rateInfo;
    bool loadingRate = false;

    List<CategoryModel> localCategories = List.from(_categories);

    List<String> getCategoryNames(String currentType) {
      return localCategories
          .where((c) => c.type == currentType)
          .map((c) => c.name)
          .toList();
    }

    String category = existingTx?.category ??
        (getCategoryNames(type).isNotEmpty
            ? getCategoryNames(type).first
            : 'Lainnya');

    final formKey = GlobalKey<FormState>();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final availableCats = getCategoryNames(type);
          if (!availableCats.contains(category) && availableCats.isNotEmpty) {
            category = availableCats.first;
          }

          Future<void> fetchUsdRate() async {
            setModalState(() {
              loadingRate = true;
              rateInfo = 'Mengambil kurs USD terbaru...';
            });
            try {
              final res = await CurrencyService.getRateToIdr('USD');
              setModalState(() {
                usdRate = res.rate;
                rateInfo = res.isFromCache
                    ? '⚠️ Offline Cache: 1 USD = ${formatRupiah(res.rate)} (${res.date})'
                    : '✅ Kurs Live: 1 USD = ${formatRupiah(res.rate)} (${res.date})';
              });
            } catch (e) {
              setModalState(() {
                usdRate = null;
                rateInfo =
                    '❌ ${e.toString().replaceFirst('Exception: ', '')}';
              });
            } finally {
              setModalState(() => loadingRate = false);
            }
          }

          Future<void> addCustomCategory() async {
            final catCtrl = TextEditingController();
            final newName = await showDialog<String>(
              context: ctx,
              builder: (dCtx) => AlertDialog(
                title: Text(
                    'Tambah Kategori ${type == 'masuk' ? 'Pemasukan' : 'Pengeluaran'}'),
                content: TextField(
                  controller: catCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Nama Kategori Baru',
                    hintText: 'Contoh: Cicilan / Bonus / Skincare',
                    border: OutlineInputBorder(),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dCtx),
                    child: const Text('Batal'),
                  ),
                  FilledButton(
                    onPressed: () {
                      final text = catCtrl.text.trim();
                      if (text.isNotEmpty) Navigator.pop(dCtx, text);
                    },
                    child: const Text('Simpan'),
                  ),
                ],
              ),
            );

            if (newName != null && newName.isNotEmpty) {
              await DbHelper.instance.insertCategory(newName, type);
              final updatedCats = await DbHelper.instance.getAllCategories();
              setModalState(() {
                localCategories = updatedCats;
                category = newName;
              });
              await _loadInitialData();
            }
          }

          final parsedInput = double.tryParse(amountCtrl.text.trim()) ?? 0;
          final convertedIdr =
              (currency == 'USD' && usdRate != null && parsedInput > 0)
                  ? parsedInput * usdRate!
                  : null;

          return Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isEdit ? 'Edit Transaksi' : 'Catat Transaksi Baru',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(
                            value: 'keluar', label: Text('Pengeluaran')),
                        ButtonSegment(value: 'masuk', label: Text('Pemasukan')),
                      ],
                      selected: {type},
                      onSelectionChanged: (v) {
                        setModalState(() {
                          type = v.first;
                          final cats = getCategoryNames(type);
                          if (cats.isNotEmpty) category = cats.first;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Keterangan (contoh: Langganan Cloud / Makan)',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Keterangan wajib diisi'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    // Input Nominal + Pilihan Mata Uang (IDR / USD)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            controller: amountCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            onChanged: (_) => setModalState(() {}),
                            decoration: InputDecoration(
                              labelText: currency == 'USD'
                                  ? 'Nominal (USD)'
                                  : 'Nominal (IDR)',
                              border: const OutlineInputBorder(),
                            ),
                            validator: (v) {
                              final numVal = double.tryParse(v?.trim() ?? '');
                              if (numVal == null || numVal <= 0) {
                                return 'Nominal > 0';
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: currency,
                            decoration: const InputDecoration(
                              labelText: 'Mata Uang',
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'IDR', child: Text('IDR')),
                              DropdownMenuItem(value: 'USD', child: Text('USD')),
                            ],
                            onChanged: (v) {
                              setModalState(() => currency = v!);
                              if (v == 'USD' && usdRate == null) {
                                fetchUsdRate();
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    if (currency == 'USD') ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.teal.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (loadingRate)
                              const LinearProgressIndicator()
                            else if (rateInfo != null)
                              Text(rateInfo!,
                                  style: const TextStyle(fontSize: 12)),
                            if (convertedIdr != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  'Disimpan sebagai: ${formatRupiah(convertedIdr)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.teal,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    // Dropdown Kategori + Tombol Tambah Kategori Kustom
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: availableCats.contains(category)
                                ? category
                                : null,
                            decoration: InputDecoration(
                              labelText:
                                  'Kategori (${type == 'masuk' ? 'Pemasukan' : 'Pengeluaran'})',
                              border: const OutlineInputBorder(),
                            ),
                            items: availableCats
                                .map((c) => DropdownMenuItem(
                                    value: c, child: Text(c)))
                                .toList(),
                            onChanged: (v) =>
                                setModalState(() => category = v!),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(
                          onPressed: addCustomCategory,
                          icon: const Icon(Icons.add),
                          tooltip: 'Buat Kategori Baru',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () async {
                        if (!formKey.currentState!.validate()) return;

                        final rawAmount = double.parse(amountCtrl.text.trim());
                        double finalIdrAmount = rawAmount;
                        String finalTitle = titleCtrl.text.trim();

                        if (currency == 'USD') {
                          if (usdRate == null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    'Kurs USD belum tersedia. Pastikan online atau sudah ada cache.'),
                              ),
                            );
                            return;
                          }
                          finalIdrAmount = rawAmount * usdRate!;
                          if (!finalTitle.contains('USD')) {
                            finalTitle = '$finalTitle (\$$rawAmount USD)';
                          }
                        }

                        final now = DateTime.now();
                        final dateStr = existingTx?.date ??
                            '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

                        final txData = TransactionModel(
                          id: existingTx?.id,
                          title: finalTitle,
                          amount: finalIdrAmount,
                          type: type,
                          category: category,
                          date: dateStr,
                        );

                        if (isEdit) {
                          await DbHelper.instance.updateTransaction(txData);
                        } else {
                          await DbHelper.instance.insertTransaction(txData);
                        }

                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadInitialData();
                      },
                      child: Text(isEdit
                          ? 'Simpan Perubahan (IDR ke SQLite)'
                          : 'Simpan Nilai Real IDR ke SQLite'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allCategoryNames =
        _categories.map((c) => c.name).toSet().toList();

    final pages = [
      _DashboardTab(
        income: _totalIncome,
        expense: _totalExpense,
        budgetLimit: _budgetLimit,
        expenseByCategory: _expenseByCategory,
        onEditLimit: _updateBudgetLimit,
      ),
      _TransactionsTab(
        transactions: _transactions,
        categoryNames: allCategoryNames,
        onEdit: (tx) => _openTransactionForm(existingTx: tx),
        onDelete: (id) async {
          await DbHelper.instance.deleteTransaction(id);
          await _loadInitialData();
        },
      ),
      const _CurrencyTab(),
      _AiAssistantTab(
        income: _totalIncome,
        expense: _totalExpense,
        budgetLimit: _budgetLimit,
        expenseByCategory: _expenseByCategory,
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('SakuMhs — Keuangan Mahasiswa')),
      body: pages[_currentIndex],
      floatingActionButton: _currentIndex <= 1
          ? FloatingActionButton.extended(
              onPressed: () => _openTransactionForm(),
              icon: const Icon(Icons.add),
              label: const Text('Transaksi'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (i) => setState(() => _currentIndex = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.dashboard), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.list_alt), label: 'Transaksi'),
          NavigationDestination(
              icon: Icon(Icons.currency_exchange), label: 'Kurs API'),
          NavigationDestination(
              icon: Icon(Icons.auto_awesome), label: 'SakuAI'),
        ],
      ),
    );
  }
}

// ==================== TAB 1: DASHBOARD & ANALISIS PENGELUARAN ====================
class _DashboardTab extends StatelessWidget {
  final double income;
  final double expense;
  final double budgetLimit;
  final Map<String, double> expenseByCategory;
  final VoidCallback onEditLimit;

  const _DashboardTab({
    required this.income,
    required this.expense,
    required this.budgetLimit,
    required this.expenseByCategory,
    required this.onEditLimit,
  });

  @override
  Widget build(BuildContext context) {
    final balance = income - expense;
    final rawRatio = budgetLimit > 0 ? (expense / budgetLimit) : 0.0;
    final clampedRatio = rawRatio.clamp(0.0, 1.0);
    final isOver = rawRatio > 1.0;
    final isNearLimit = rawRatio >= 0.8 && !isOver;

    final progressColor =
        isOver ? Colors.red : (isNearLimit ? Colors.orange : Colors.teal);

    final sortedCategories = expenseByCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: Theme.of(context).colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Saldo Berjalan (Lokal SQLite)'),
                const SizedBox(height: 6),
                Text(formatRupiah(balance),
                    style: const TextStyle(
                        fontSize: 28, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Masuk: ${formatRupiah(income)}',
                        style: const TextStyle(
                            color: Colors.green, fontWeight: FontWeight.w600)),
                    Text('Keluar: ${formatRupiah(expense)}',
                        style: const TextStyle(
                            color: Colors.red, fontWeight: FontWeight.w600)),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Limit Anggaran Bulanan',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    TextButton(onPressed: onEditLimit, child: const Text('Ubah')),
                  ],
                ),
                LinearProgressIndicator(
                  value: clampedRatio,
                  minHeight: 12,
                  borderRadius: BorderRadius.circular(6),
                  color: progressColor,
                ),
                const SizedBox(height: 8),
                Text(
                  '${formatRupiah(expense)} / ${formatRupiah(budgetLimit)} (${(rawRatio * 100).toStringAsFixed(0)}%)',
                  style: TextStyle(
                    color: isOver || isNearLimit ? progressColor : null,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (isOver)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('⚠️ Pengeluaran melebihi batas anggaran bulanan!',
                        style: TextStyle(
                            color: Colors.red, fontWeight: FontWeight.bold)),
                  )
                else if (isNearLimit)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('⚠️ Pengeluaran mendekati batas anggaran (≥80%).',
                        style: TextStyle(
                            color: Colors.orange, fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text('Analisis Pengeluaran per Kategori',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        if (sortedCategories.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('Belum ada data pengeluaran. Tekan tombol + Transaksi.'),
            ),
          )
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: sortedCategories.map((e) {
                  final pct = expense > 0 ? (e.value / expense) : 0.0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(e.key,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            Text(
                              '${formatRupiah(e.value)} (${(pct * 100).toStringAsFixed(1)}%)',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: pct,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
      ],
    );
  }
}

// ==================== TAB 2: TRANSAKSI (FILTER, EDIT, HAPUS) ====================
class _TransactionsTab extends StatefulWidget {
  final List<TransactionModel> transactions;
  final List<String> categoryNames;
  final Function(TransactionModel) onEdit;
  final Function(int) onDelete;

  const _TransactionsTab({
    required this.transactions,
    required this.categoryNames,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_TransactionsTab> createState() => _TransactionsTabState();
}

class _TransactionsTabState extends State<_TransactionsTab> {
  String _filterType = 'semua';
  String _filterCategory = 'Semua';

  @override
  Widget build(BuildContext context) {
    final filterOptions = ['Semua', ...widget.categoryNames];
    if (!filterOptions.contains(_filterCategory)) {
      _filterCategory = 'Semua';
    }

    final filtered = widget.transactions.where((tx) {
      final matchType = _filterType == 'semua' || tx.type == _filterType;
      final matchCat =
          _filterCategory == 'Semua' || tx.category == _filterCategory;
      return matchType && matchCat;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _filterType,
                  isDense: true,
                  decoration: const InputDecoration(
                    labelText: 'Tipe',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'semua', child: Text('Semua Tipe')),
                    DropdownMenuItem(value: 'keluar', child: Text('Pengeluaran')),
                    DropdownMenuItem(value: 'masuk', child: Text('Pemasukan')),
                  ],
                  onChanged: (v) => setState(() => _filterType = v!),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _filterCategory,
                  isDense: true,
                  decoration: const InputDecoration(
                    labelText: 'Kategori',
                    border: OutlineInputBorder(),
                  ),
                  items: filterOptions
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) => setState(() => _filterCategory = v!),
                ),
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: Text('Tidak ada transaksi sesuai filter.'),
                )
              : ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (ctx, i) {
                    final tx = filtered[i];
                    final isIncome = tx.type == 'masuk';
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: isIncome
                            ? Colors.green.shade100
                            : Colors.red.shade100,
                        child: Icon(
                          isIncome ? Icons.arrow_downward : Icons.arrow_upward,
                          color: isIncome ? Colors.green : Colors.red,
                        ),
                      ),
                      title: Text(tx.title),
                      subtitle: Text('${tx.category} • ${tx.date}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${isIncome ? '+' : '-'} ${formatRupiah(tx.amount)}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isIncome ? Colors.green : Colors.red,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 20),
                            tooltip: 'Edit',
                            onPressed: () => widget.onEdit(tx),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, size: 20),
                            tooltip: 'Hapus',
                            onPressed: () => widget.onDelete(tx.id!),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

// ==================== TAB 3: PUBLIC API KURS ====================
class _CurrencyTab extends StatefulWidget {
  const _CurrencyTab();

  @override
  State<_CurrencyTab> createState() => _CurrencyTabState();
}

class _CurrencyTabState extends State<_CurrencyTab> {
  final _amountCtrl = TextEditingController(text: '10');
  String _selectedCurrency = 'USD';
  bool _loading = false;
  String? _resultText;
  String? _statusNote;

  Future<void> _convert() async {
    final amount = double.tryParse(_amountCtrl.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Masukkan nominal mata uang yang valid.')),
      );
      return;
    }

    setState(() {
      _loading = true;
      _statusNote = null;
    });

    try {
      final res = await CurrencyService.getRateToIdr(_selectedCurrency);
      final converted = amount * res.rate;
      setState(() {
        _resultText =
            '$amount $_selectedCurrency = ${formatRupiah(converted)}\n(1 $_selectedCurrency = ${formatRupiah(res.rate)})';
        _statusNote = res.isFromCache
            ? '⚠️ ${res.warning} (Data tanggal ${res.date})'
            : '✅ Sumber: Frankfurter API (Update ${res.date})';
      });
    } catch (e) {
      setState(() {
        _resultText = null;
        _statusNote = '❌ ${e.toString().replaceFirst('Exception: ', '')}';
      });
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Konversi Langganan Digital (Public API)',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text(
              'Hitung estimasi biaya langganan (Cloud, Spotify, Hosting) dari mata uang asing ke Rupiah.'),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Nominal',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _selectedCurrency,
                  decoration: const InputDecoration(
                    labelText: 'Mata Uang',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'USD', child: Text('USD')),
                    DropdownMenuItem(value: 'EUR', child: Text('EUR')),
                    DropdownMenuItem(value: 'SGD', child: Text('SGD')),
                  ],
                  onChanged: (v) => setState(() => _selectedCurrency = v!),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _loading ? null : _convert,
            icon: const Icon(Icons.sync),
            label: Text(_loading ? 'Mengambil Kurs...' : 'Konversi ke IDR'),
          ),
          const SizedBox(height: 20),
          if (_resultText != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_resultText!,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
              ),
            ),
          if (_statusNote != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_statusNote!),
            ),
        ],
      ),
    );
  }
}

// ==================== TAB 4: ASISTEN AI (GEMINI) ====================
class _AiAssistantTab extends StatefulWidget {
  final double income;
  final double expense;
  final double budgetLimit;
  final Map<String, double> expenseByCategory;

  const _AiAssistantTab({
    required this.income,
    required this.expense,
    required this.budgetLimit,
    required this.expenseByCategory,
  });

  @override
  State<_AiAssistantTab> createState() => _AiAssistantTabState();
}

class _AiAssistantTabState extends State<_AiAssistantTab> {
  final _questionCtrl = TextEditingController(
      text: 'Analisis pengeluaranku bulan ini dan beri saran hemat.');
  bool _loading = false;
  String? _aiResponse;

  Future<void> _askWithConsent() async {
    final question = _questionCtrl.text.trim();
    if (question.isEmpty) return;

    final agreed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Persetujuan Privasi Data (UU PDP)'),
        content: const Text(
          'Untuk analisis AI, aplikasi HANYA akan mengirim angka total per kategori secara anonim (tanpa nama, email, atau catatan transaksi Anda) ke layanan Gemini API.\n\nApakah Anda setuju melanjutkan?',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Tolak')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Setuju & Analisis')),
        ],
      ),
    );

    if (agreed != true) return;

    setState(() {
      _loading = true;
      _aiResponse = null;
    });

    try {
      final reply = await GeminiService.analyzeBudget(
        totalIncome: widget.income,
        totalExpense: widget.expense,
        budgetLimit: widget.budgetLimit,
        expenseByCategory: widget.expenseByCategory,
        userQuestion: question,
      );
      setState(() => _aiResponse = reply);
    } catch (e) {
      setState(() =>
          _aiResponse = '❌ ${e.toString().replaceFirst('Exception: ', '')}');
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('SakuAI — Asisten Analisis Anggaran',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        const Text(
            'Tanyakan evaluasi pengeluaran atau tips hemat. Data dikirim secara anonim setelah persetujuan Anda.'),
        const SizedBox(height: 12),
        TextField(
          controller: _questionCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Pertanyaan untuk SakuAI',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _loading ? null : _askWithConsent,
          icon: const Icon(Icons.auto_awesome),
          label: Text(_loading ? 'Menganalisis...' : 'Tanya SakuAI'),
        ),
        const SizedBox(height: 16),
        if (_aiResponse != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SelectableText(_aiResponse!),
            ),
          ),
      ],
    );
  }
}