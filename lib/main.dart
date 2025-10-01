import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MiBankApp());
}

class MiBankApp extends StatelessWidget {
  const MiBankApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mi Bank de Apuestas',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
      ),
      home: const HomePage(),
      debugShowCheckedModeBanner: false,
      locale: const Locale('es'),
    );
  }
}

class Bet {
  String id;
  DateTime date;
  double stake;
  double odds;
  String market;
  String result; // pending, win, lose
  double profit;
  Bet({required this.id, required this.date, required this.stake, required this.odds, required this.market, required this.result, required this.profit});
  factory Bet.fromJson(Map<String,dynamic> j) => Bet(
    id: j['id'],
    date: DateTime.parse(j['date']),
    stake: (j['stake'] as num).toDouble(),
    odds: (j['odds'] as num).toDouble(),
    market: j['market'],
    result: j['result'],
    profit: (j['profit'] as num).toDouble()
  );
  Map<String,dynamic> toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'stake': stake,
    'odds': odds,
    'market': market,
    'result': result,
    'profit': profit,
  };
}

class Store {
  static const key = 'mi_bank_data_v1';
  double starting = 500.0;
  List<Bet> bets = [];
  double get current {
    double b = starting;
    for (var bt in bets) b += bt.profit;
    return b;
  }
  int get wins => bets.where((b) => b.result == 'win').length;
  int get total => bets.length;
  double get totalStaked => bets.fold(0.0, (s,b)=> s + b.stake);
  double get roi => totalStaked==0 ? 0.0 : ((current - starting)/totalStaked)*100;
  Map<String,dynamic> toJson()=>{'starting':starting,'bets':bets.map((b)=>b.toJson()).toList()};
  factory Store.fromJson(Map<String,dynamic> j){
    final s=Store();
    s.starting = (j['starting'] as num?)?.toDouble() ?? 500.0;
    s.bets = (j['bets'] as List?)?.map((e)=>Bet.fromJson(e)).toList() ?? [];
    return s;
  }
  static Future<Store> load() async {
    final p=await SharedPreferences.getInstance();
    final raw=p.getString(key);
    if(raw==null) return Store();
    try{ return Store.fromJson(json.decode(raw)); }catch(_){ return Store(); }
  }
  Future<void> save() async {
    final p=await SharedPreferences.getInstance();
    await p.setString(key, json.encode(toJson()));
  }
}

class HomePage extends StatefulWidget { const HomePage({super.key}); @override State<HomePage> createState() => _HomePageState(); }

class _HomePageState extends State<HomePage> {
  late Store store=Store();
  bool loading=true;
  @override void initState(){ super.initState(); _load(); }
  Future<void> _load() async { store = await Store.load(); setState(()=>loading=false); }
  Future<void> _save() async { await store.save(); setState((){}); }

  void _addBetDialog(){
    final stakeC = TextEditingController();
    final oddsC = TextEditingController();
    final marketC = TextEditingController();
    String result='pending';
    showDialog(context: context, builder: (_)=>AlertDialog(
      title: const Text('Añadir apuesta'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: stakeC, decoration: const InputDecoration(labelText: 'Stake (cantidad)'), keyboardType: TextInputType.numberWithOptions(decimal:true)),
        TextField(controller: oddsC, decoration: const InputDecoration(labelText: 'Cuota (ej. 1.95)'), keyboardType: TextInputType.numberWithOptions(decimal:true)),
        TextField(controller: marketC, decoration: const InputDecoration(labelText: 'Mercado / nota')),
        const SizedBox(height:8),
        DropdownButton<String>(value: result, items: const [
          DropdownMenuItem(value:'pending', child: Text('pendiente')),
          DropdownMenuItem(value:'win', child: Text('win')),
          DropdownMenuItem(value:'lose', child: Text('lose')),
        ], onChanged: (v){ result = v ?? 'pending'; setState((){}); }),
      ])),
      actions: [
        TextButton(onPressed: ()=>Navigator.pop(context), child: const Text('Cancelar')),
        ElevatedButton(onPressed: (){
          final stake = double.tryParse(stakeC.text) ?? 0.0;
          final odds = double.tryParse(oddsC.text) ?? 0.0;
          if(stake<=0 || odds<=1.0) return;
          final profit = result=='win' ? stake*(odds-1.0) : (result=='lose' ? -stake : 0.0);
          final b = Bet(id: DateTime.now().millisecondsSinceEpoch.toString(), date: DateTime.now(), stake: stake, odds: odds, market: marketC.text, result: result, profit: profit);
          store.bets.insert(0,b);
          _save();
          Navigator.pop(context);
        }, child: const Text('Añadir'))
      ],
    ));
  }

  void _showBet(Bet b){
    showDialog(context: context, builder: (_)=>AlertDialog(
      title: const Text('Detalle de apuesta'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Mercado: ${b.market}'),
        Text('Stake: ${b.stake}'),
        Text('Cuota: ${b.odds}'),
        Text('Resultado: ${b.result}'),
        Text('Profit: ${b.profit}'),
        Text('Fecha: ${DateFormat.yMd().add_jm().format(b.date)}'),
      ]),
      actions: [
        TextButton(onPressed: ()=>Navigator.pop(context), child: const Text('Cerrar')),
        TextButton(onPressed: (){ setState(()=>{ store.bets.removeWhere((x)=>x.id==b.id); _save(); }); Navigator.pop(context); }, child: const Text('Eliminar', style: TextStyle(color: Colors.red))),
        TextButton(onPressed: (){ setState(()=>{ b.result = b.result=='pending'?'win':(b.result=='win'?'lose':'pending'); b.profit = b.result=='win'? b.stake*(b.odds-1.0) : (b.result=='lose'? -b.stake : 0.0); _save(); }); Navigator.pop(context); }, child: const Text('Cambiar resultado')),
      ],
    ));
  }

  String fmt(double v) => NumberFormat.currency(symbol: '', decimalDigits: 2).format(v);

  @override
  Widget build(BuildContext context) {
    if(loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final success = store.total==0 ? 0.0 : (store.wins / store.total) * 100.0;
    return Scaffold(
      appBar: AppBar(title: const Text('Mi Bank de Apuestas')),
      floatingActionButton: FloatingActionButton(onPressed: _addBetDialog, child: const Icon(Icons.add)),
      body: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Card(elevation: 4, child: Padding(padding: const EdgeInsets.all(12), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ Text('Bankroll inicial: ${fmt(store.starting)}'), const SizedBox(height:6), Text('Bankroll actual: ${fmt(store.current)}', style: const TextStyle(fontWeight: FontWeight.bold)), ]),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [ Text('Total apostado: ${fmt(store.totalStaked)}'), const SizedBox(height:6), Text('ROI: ${store.roi.toStringAsFixed(2)}%'), const SizedBox(height:6), Text('Acierto: ${success.toStringAsFixed(1)}%'), ]),
        ]))),
        const SizedBox(height:12),
        const Text('Historial de apuestas', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height:8),
        Expanded(child: store.bets.isEmpty ? const Center(child: Text('No hay apuestas aún. Pulsa + para añadir.')) : ListView.builder(itemCount: store.bets.length, itemBuilder: (context,idx){
          final b = store.bets[idx];
          return Card(elevation:2, color: b.result=='win' ? Colors.green[50] : (b.result=='lose' ? Colors.red[50] : null), child: ListTile(
            leading: CircleAvatar(child: Text(b.result=='win' ? 'W' : (b.result=='lose' ? 'L' : '?'))),
            title: Text('${b.market} — ${fmt(b.stake)} @ ${b.odds}'),
            subtitle: Text(DateFormat.yMd().add_jm().format(b.date)),
            trailing: Text((b.profit>=0?'+':'') + fmt(b.profit)),
            onTap: ()=>_showBet(b),
          ));
        }))
      ])),
    );
  }
}