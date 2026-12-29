import 'package:flutter/material.dart';
import 'package:mes_taches/ecrans/ecran_detail.dart';
import 'package:mes_taches/ecrans/ecran_formulaire.dart';
import 'package:mes_taches/etat/etat_taches.dart';
import 'package:mes_taches/etat/taches_vm.dart';
import 'package:mes_taches/modele/taches.dart';
import 'package:mes_taches/widgets/detail_tache_contenu.dart';
import 'package:mes_taches/widgets/tuile_tache.dart';
import 'package:provider/provider.dart';

export 'package:mes_taches/etat/etat_taches.dart' show FiltreTaches, TriTaches;

/// Écran principal de l'application « Mes tâches ».
///
/// [StatelessWidget] pur : aucune requête HTTP n'est déclenchée dans [build]
/// et aucune copie de la liste des tâches ne vit dans l'écran. Toutes les
/// données et actions passent par le [TachesViewModel] fourni via `provider`.
class EcranAccueil extends StatelessWidget {
  const EcranAccueil({super.key, this.aujourdhui});

  /// Date de référence injectée (défaut : maintenant).
  final DateTime? aujourdhui;

  void _afficherErreur(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _basculerTache(BuildContext context, String id) async {
    final erreur = await context.read<TachesViewModel>().basculerTache(id);
    if (erreur != null && context.mounted) {
      _afficherErreur(context, erreur);
    }
  }

  Future<bool> _confirmerSuppressionListe(
    BuildContext context,
    String id,
  ) async {
    final vm = context.read<TachesViewModel>();
    if (vm.operationEnCours(id)) return false;
    final erreur = await vm.supprimerTache(id);
    if (erreur != null) {
      if (context.mounted) {
        _afficherErreur(context, erreur);
      }
      return false;
    }
    return true;
  }

  Future<void> _supprimerDepuisPanneau(BuildContext context, String id) async {
    final erreur = await context.read<TachesViewModel>().supprimerTache(id);
    if (erreur != null && context.mounted) {
      _afficherErreur(context, erreur);
    }
  }

  Future<void> _ouvrirFormulaireCreation(
    BuildContext context,
    DateTime dateRef,
  ) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EcranFormulaire(dateReference: dateRef),
      ),
    );
  }

  Future<void> _ouvrirDetailMobile(
    BuildContext context,
    String idTache,
    DateTime dateRef,
  ) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => EcranDetail(idTache: idTache, aujourdhui: dateRef),
      ),
    );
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

  String _messageFiltreVide(FiltreTaches filtre) => switch (filtre) {
    FiltreTaches.toutes => 'Aucune tâche',
    FiltreTaches.aFaire => 'Aucune tâche à faire',
    FiltreTaches.faites => 'Aucune tâche faite',
  };

  Widget _construireVueVide(BuildContext context, String message) {
    return RefreshIndicator(
      onRefresh: () => context.read<TachesViewModel>().charger(),
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.task_alt,
                      size: 64,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      message,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _construireListeDonnees(
    BuildContext context,
    TachesViewModel vm,
    DateTime dateRef,
    bool estGrandEcran,
  ) {
    final base = vm.tachesFiltrees;

    if (base.isEmpty) {
      return _construireVueVide(context, _messageFiltreVide(vm.filtreActif));
    }

    if (vm.triActif == TriTaches.echeance) {
      return RefreshIndicator(
        onRefresh: () => context.read<TachesViewModel>().charger(),
        child: _construireListeGroupeeParEcheance(
          context,
          vm,
          base,
          dateRef,
          estGrandEcran,
        ),
      );
    }

    final listeTriee = List<Tache>.from(base);
    switch (vm.triActif) {
      case TriTaches.priorite:
        listeTriee.sort((a, b) {
          final comp = b.priorite.index.compareTo(a.priorite.index);
          return comp != 0 ? comp : a.titre.compareTo(b.titre);
        });
      case TriTaches.titre:
        listeTriee.sort((a, b) => a.titre.compareTo(b.titre));
      case TriTaches.defaut:
      case TriTaches.echeance:
        break;
    }

    return RefreshIndicator(
      onRefresh: () => context.read<TachesViewModel>().charger(),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 88),
        itemCount: listeTriee.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final tache = listeTriee[index];
          return _construireTuileDismissible(
            context,
            vm,
            tache,
            dateRef,
            estGrandEcran,
          );
        },
      ),
    );
  }

  Widget _construireListeGroupeeParEcheance(
    BuildContext context,
    TachesViewModel vm,
    List<Tache> items,
    DateTime dateRef,
    bool estGrandEcran,
  ) {
    final enRetard = <Tache>[];
    final datees = <Tache>[];
    final hebdo = <Tache>[];
    final sansEcheance = <Tache>[];

    for (final t in items) {
      if (estEnRetard(t, aujourdhui: dateRef)) {
        enRetard.add(t);
      } else {
        switch (t.echeance) {
          case DatePrecise():
            datees.add(t);
          case Hebdomadaire():
            hebdo.add(t);
          case SansEcheance():
            sansEcheance.add(t);
        }
      }
    }

    enRetard.sort((a, b) {
      final da = (a.echeance as DatePrecise).date;
      final db = (b.echeance as DatePrecise).date;
      return da.compareTo(db);
    });

    datees.sort((a, b) {
      final da = (a.echeance as DatePrecise).date;
      final db = (b.echeance as DatePrecise).date;
      return da.compareTo(db);
    });

    hebdo.sort((a, b) {
      final ja = (a.echeance as Hebdomadaire).jourSemaine;
      final jb = (b.echeance as Hebdomadaire).jourSemaine;
      return ja.compareTo(jb);
    });

    final sections = <({String titre, List<Tache> taches, Color? couleur})>[
      (
        titre: 'En retard',
        taches: enRetard,
        couleur: Theme.of(context).colorScheme.error,
      ),
      (titre: 'Datées', taches: datees, couleur: null),
      (titre: 'Hebdomadaires', taches: hebdo, couleur: null),
      (titre: 'Sans échéance', taches: sansEcheance, couleur: null),
    ];

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        for (final section in sections)
          if (section.taches.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: Theme.of(context).colorScheme.surfaceContainerHighest
                  .withAlpha(60),
              child: Text(
                section.titre,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color:
                      section.couleur ??
                      Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            for (var i = 0; i < section.taches.length; i++) ...[
              _construireTuileDismissible(
                context,
                vm,
                section.taches[i],
                dateRef,
                estGrandEcran,
              ),
              if (i < section.taches.length - 1) const Divider(height: 1),
            ],
          ],
      ],
    );
  }

  Widget _construireTuileDismissible(
    BuildContext context,
    TachesViewModel vm,
    Tache tache,
    DateTime dateRef,
    bool estGrandEcran,
  ) {
    final enCours = vm.operationEnCours(tache.id);

    return Dismissible(
      key: ValueKey(tache.id),
      direction: enCours ? DismissDirection.none : DismissDirection.endToStart,
      background: Container(
        color: Theme.of(context).colorScheme.error,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      confirmDismiss: (_) => _confirmerSuppressionListe(context, tache.id),
      child: TuileTache(
        tache: tache,
        aujourdhui: dateRef,
        estSelectionnee: estGrandEcran && vm.idTacheSelectionnee == tache.id,
        enCours: enCours,
        onBasculer: (_) => _basculerTache(context, tache.id),
        onOuvrir: () {
          if (estGrandEcran) {
            context.read<TachesViewModel>().selectionnerTache(tache.id);
          } else {
            _ouvrirDetailMobile(context, tache.id, dateRef);
          }
        },
      ),
    );
  }

  Widget _construireEnTeteFixe(BuildContext context, TachesViewModel vm) {
    final b = vm.bilanTaches;
    final nbAFaire = vm.nombreAFaire;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant.withAlpha(80),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  '$nbAFaire à faire',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${b.faites}/${b.total} terminées',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: Theme.of(context).colorScheme.outline),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<FiltreTaches>(
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 4),
                ),
              ),
              segments: FiltreTaches.values
                  .map(
                    (f) => ButtonSegment<FiltreTaches>(
                      value: f,
                      label: Text(f.libelle, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              selected: {vm.filtreActif},
              onSelectionChanged: (nouveauSet) {
                context.read<TachesViewModel>().changerFiltre(nouveauSet.first);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirePanneauDetail(
    BuildContext context,
    TachesViewModel vm,
    DateTime dateRef,
  ) {
    final selectionnee = vm.tacheSelectionnee;
    if (selectionnee == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.touch_app_outlined,
                size: 64,
                color: Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(height: 16),
              Text(
                'Sélectionnez une tâche pour voir ses détails',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: Theme.of(context).colorScheme.outline),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return DetailTacheContenu(
      tache: selectionnee,
      aujourdhui: dateRef,
      enCours: vm.operationEnCours(selectionnee.id),
      onBasculerFait: () => _basculerTache(context, selectionnee.id),
      onModifier: () => _ouvrirModification(context, selectionnee, dateRef),
      onSupprimer: () => _supprimerDepuisPanneau(context, selectionnee.id),
    );
  }

  Widget _construireContenuCharge(
    BuildContext context,
    TachesViewModel vm,
    DateTime dateRef, {
    required bool estVide,
    required bool estGrandEcran,
  }) {
    final zoneListe = estVide
        ? _construireVueVide(context, 'Aucune tâche')
        : _construireListeDonnees(context, vm, dateRef, estGrandEcran);

    if (estGrandEcran) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 380,
            child: Column(
              children: [
                _construireEnTeteFixe(context, vm),
                Expanded(child: zoneListe),
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: _construirePanneauDetail(context, vm, dateRef)),
        ],
      );
    }

    return Column(
      children: [
        _construireEnTeteFixe(context, vm),
        Expanded(child: zoneListe),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateRef = aujourdhui ?? DateTime.now();
    final vm = context.watch<TachesViewModel>();
    final etat = vm.etat;
    final peutAjouter = etat is EtatDonnees || etat is EtatVide;

    return LayoutBuilder(
      builder: (context, constraints) {
        final estGrandEcran = constraints.maxWidth >= 840;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Mes tâches'),
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'Rafraîchir',
                onPressed: etat is EtatChargement
                    ? null
                    : () => context.read<TachesViewModel>().charger(),
              ),
              IconButton(
                icon: Icon(
                  vm.modeOptimiste ? Icons.bolt : Icons.bolt_outlined,
                  color: vm.modeOptimiste
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
                tooltip: vm.modeOptimiste
                    ? 'Coche optimiste activée (E2)'
                    : 'Activer la coche optimiste (E2)',
                onPressed: () => context
                    .read<TachesViewModel>()
                    .changerModeOptimiste(!vm.modeOptimiste),
              ),
              PopupMenuButton<TriTaches>(
                icon: const Icon(Icons.sort),
                tooltip: 'Trier la liste',
                initialValue: vm.triActif,
                onSelected: (tri) =>
                    context.read<TachesViewModel>().changerTri(tri),
                itemBuilder: (context) => TriTaches.values
                    .map(
                      (t) => PopupMenuItem<TriTaches>(
                        value: t,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 20,
                              child: vm.triActif == t
                                  ? const Icon(Icons.check, size: 18)
                                  : null,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                t.libelle,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
          // Traitement exhaustif des quatre états scellés (B2) :
          body: switch (etat) {
            EtatChargement(
              :final estReessai,
              :final numeroReessai,
              :final totalReessais,
            ) =>
              _VueChargement(
                estReessai: estReessai,
                numeroReessai: numeroReessai,
                totalReessais: totalReessais,
              ),
            EtatErreur(:final message) => _VueErreur(
              message: message,
              onReessayer: () => context.read<TachesViewModel>().charger(),
            ),
            EtatVide() => _construireContenuCharge(
              context,
              vm,
              dateRef,
              estVide: true,
              estGrandEcran: estGrandEcran,
            ),
            EtatDonnees() => _construireContenuCharge(
              context,
              vm,
              dateRef,
              estVide: false,
              estGrandEcran: estGrandEcran,
            ),
          },
          floatingActionButton: peutAjouter
              ? FloatingActionButton.extended(
                  onPressed: vm.creationEnCours
                      ? null
                      : () => _ouvrirFormulaireCreation(context, dateRef),
                  icon: const Icon(Icons.add),
                  label: const Text('Ajouter'),
                )
              : null,
        );
      },
    );
  }
}

class _VueChargement extends StatelessWidget {
  const _VueChargement({
    required this.estReessai,
    required this.numeroReessai,
    required this.totalReessais,
  });

  final bool estReessai;
  final int numeroReessai;
  final int totalReessais;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            if (estReessai) ...[
              const SizedBox(height: 16),
              Text(
                'Nouvelle tentative ($numeroReessai/$totalReessais)…',
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _VueErreur extends StatelessWidget {
  const _VueErreur({required this.message, required this.onReessayer});

  final String message;
  final VoidCallback onReessayer;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 56,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              style: Theme.of(context).textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onReessayer,
              child: const Text('Réessayer'),
            ),
          ],
        ),
      ),
    );
  }
}
