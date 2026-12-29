import 'package:flutter/material.dart';
import 'package:mes_taches/ecrans/ecran_formulaire.dart';
import 'package:mes_taches/etat/taches_vm.dart';
import 'package:mes_taches/modele/taches.dart';
import 'package:mes_taches/widgets/detail_tache_contenu.dart';
import 'package:provider/provider.dart';

/// Écran de consultation et d'action sur une tâche (vue mobile).
///
/// Ne stocke aucune copie locale de la tâche : il ne reçoit que [idTache] et
/// observe la tâche correspondante dans le [TachesViewModel] partagé (B3).
class EcranDetail extends StatelessWidget {
  const EcranDetail({required this.idTache, this.aujourdhui, super.key});

  /// Identifiant de la tâche à afficher.
  final String idTache;

  /// Date de référence pour déterminer le retard (défaut : maintenant).
  final DateTime? aujourdhui;

  Future<void> _basculerFait(BuildContext context) async {
    final erreur = await context.read<TachesViewModel>().basculerTache(idTache);
    if (erreur != null && context.mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(erreur)));
    }
  }

  Future<void> _ouvrirModification(
    BuildContext context,
    Tache tache,
    DateTime dateRef,
  ) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            EcranFormulaire(tacheExistante: tache, dateReference: dateRef),
      ),
    );
  }

  Future<void> _supprimer(BuildContext context) async {
    final erreur = await context.read<TachesViewModel>().supprimerTache(
      idTache,
    );
    if (!context.mounted) return;
    if (erreur != null) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(erreur)));
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final dateRef = aujourdhui ?? DateTime.now();
    final tache = context.select<TachesViewModel, Tache?>(
      (vm) => vm.tacheParId(idTache),
    );
    final enCours = context.select<TachesViewModel, bool>(
      (vm) => vm.operationEnCours(idTache),
    );

    if (tache == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Détail de la tâche')),
        body: const Center(child: Text('Tâche introuvable.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Détail de la tâche'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Modifier',
            onPressed: enCours
                ? null
                : () => _ouvrirModification(context, tache, dateRef),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Supprimer',
            onPressed: enCours ? null : () => _supprimer(context),
          ),
        ],
      ),
      body: DetailTacheContenu(
        tache: tache,
        aujourdhui: dateRef,
        enCours: enCours,
        onBasculerFait: () => _basculerFait(context),
        onModifier: () => _ouvrirModification(context, tache, dateRef),
        onSupprimer: () => _supprimer(context),
      ),
    );
  }
}
