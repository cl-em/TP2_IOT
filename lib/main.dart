import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:mes_taches/donnees/depot_taches.dart';
import 'package:mes_taches/donnees/service_taches.dart';
import 'package:mes_taches/ecrans/ecran_accueil.dart';
import 'package:mes_taches/etat/taches_vm.dart';
import 'package:provider/provider.dart';

/// Adresse unique du service REST des tâches (§ 4.1).
///
/// Surchargeable au lancement via :
/// `flutter run -d chrome --dart-define=TACHES_URL=http://localhost:8081/`
const adresseTaches = String.fromEnvironment(
  'TACHES_URL',
  defaultValue: 'http://localhost:8080/',
);

void main() {
  runApp(
    MultiProvider(
      providers: [
        Provider<DepotTaches>(
          create: (_) => DepotTachesDistant(
            ServiceTaches(
              client: http.Client(),
              base: Uri.parse(adresseTaches),
            ),
          ),
        ),
        ChangeNotifierProvider<TachesViewModel>(
          create: (context) =>
              TachesViewModel(depot: context.read<DepotTaches>())..charger(),
        ),
      ],
      child: const MesTachesApp(),
    ),
  );
}

/// Application principale « Mes tâches ».
class MesTachesApp extends StatelessWidget {
  const MesTachesApp({super.key, this.aujourdhui});

  /// Date de référence pour la gestion des retards (facultative, utile pour les tests).
  final DateTime? aujourdhui;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mes tâches',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: EcranAccueil(aujourdhui: aujourdhui),
    );
  }
}
