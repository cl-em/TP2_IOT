import 'package:flutter/material.dart';
import 'package:mes_taches/etat/taches_vm.dart';
import 'package:mes_taches/modele/taches.dart';
import 'package:provider/provider.dart';

/// Écran de création (C1) ou de modification (bonus E3) d'une tâche.
///
/// L'enregistrement passe par [TachesViewModel] : le formulaire ne se ferme
/// qu'après confirmation du service (`201` ou `200`). En cas de refus (`400`)
/// ou d'échec réseau/serveur, il reste ouvert avec toutes les saisies intactes
/// et affiche le message d'erreur dans une [SnackBar].
class EcranFormulaire extends StatefulWidget {
  const EcranFormulaire({super.key, this.tacheExistante, this.dateReference});

  /// La tâche existante en cas de modification, ou `null` en création.
  final Tache? tacheExistante;

  /// Date de référence pour valider l'antériorité (défaut : maintenant).
  final DateTime? dateReference;

  @override
  State<EcranFormulaire> createState() => _EcranFormulaireState();
}

class _EcranFormulaireState extends State<EcranFormulaire> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _titreController;
  late final TextEditingController _noteController;

  late Priorite _priorite;
  DateTime? _dateChoisie;
  int? _jourHebdoChoisi;

  // Type d'échéance sélectionné : 0 = aucune, 1 = date précise, 2 = hebdomadaire
  int _typeEcheance = 0;
  bool _enregistrementEnCours = false;

  DateTime get _aujourdhuiRef {
    final now = widget.dateReference ?? DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  DateTime? get _dateInitialeExistante =>
      switch (widget.tacheExistante?.echeance) {
        DatePrecise(:final date) => DateTime(date.year, date.month, date.day),
        _ => null,
      };

  @override
  void initState() {
    super.initState();
    final t = widget.tacheExistante;
    _titreController = TextEditingController(text: t?.titre ?? '');
    _noteController = TextEditingController(text: t?.note ?? '');
    _priorite = t?.priorite ?? Priorite.normale;
    final echeanceInitiale = t?.echeance ?? const Echeance.aucune();

    switch (echeanceInitiale) {
      case SansEcheance():
        _typeEcheance = 0;
      case DatePrecise(:final date):
        _typeEcheance = 1;
        _dateChoisie = date;
      case Hebdomadaire(:final jourSemaine):
        _typeEcheance = 2;
        _jourHebdoChoisi = jourSemaine;
    }
  }

  @override
  void dispose() {
    _titreController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _choisirDate() async {
    final initiale =
        _dateChoisie != null && !_dateChoisie!.isBefore(_aujourdhuiRef)
        ? _dateChoisie!
        : _aujourdhuiRef;

    final date = await showDatePicker(
      context: context,
      initialDate: initiale,
      firstDate: _aujourdhuiRef,
      lastDate: DateTime(2040, 12, 31),
    );

    if (date != null && mounted) {
      setState(() {
        _dateChoisie = date;
        _typeEcheance = 1;
      });
    }
  }

  Future<void> _enregistrer() async {
    if (_enregistrementEnCours) return;
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final titreNettoye = _titreController.text.trim();
    final noteBrute = _noteController.text.trim();
    final noteNettoyee = noteBrute.isEmpty ? null : noteBrute;

    final Echeance echeanceFinale = switch (_typeEcheance) {
      1 when _dateChoisie != null => Echeance.date(_dateChoisie!),
      2 when _jourHebdoChoisi != null => Echeance.hebdomadaire(
        _jourHebdoChoisi!,
      ),
      _ => const Echeance.aucune(),
    };

    setState(() => _enregistrementEnCours = true);

    final vm = context.read<TachesViewModel>();
    final tExistante = widget.tacheExistante;
    final String? erreur;
    if (tExistante != null) {
      final modifiee = tExistante.copierAvec(
        titre: titreNettoye,
        priorite: _priorite,
        echeance: echeanceFinale,
        note: noteNettoyee,
      );
      erreur = await vm.modifierTache(modifiee);
    } else {
      erreur = await vm.creerTache(
        titre: titreNettoye,
        priorite: _priorite,
        echeance: echeanceFinale,
        note: noteNettoyee,
      );
    }

    if (!mounted) return;
    if (erreur != null) {
      setState(() => _enregistrementEnCours = false);
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(erreur)));
      return;
    }

    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final estModification = widget.tacheExistante != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(estModification ? 'Modifier la tâche' : 'Nouvelle tâche'),
        actions: [
          TextButton(
            onPressed: _enregistrementEnCours ? null : _enregistrer,
            child: const Text('Enregistrer'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Champ Titre
                  TextFormField(
                    controller: _titreController,
                    enabled: !_enregistrementEnCours,
                    decoration: const InputDecoration(
                      labelText: 'Titre *',
                      hintText: 'Que devez-vous accomplir ?',
                      border: OutlineInputBorder(),
                    ),
                    autofocus: !estModification,
                    validator: (valeur) {
                      final texte = (valeur ?? '').trim();
                      if (texte.isEmpty) {
                        return 'Le titre est obligatoire.';
                      }
                      if (texte.length > 60) {
                        return 'Le titre ne doit pas dépasser 60 caractères.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 20),

                  // Champ Priorité
                  Text(
                    'Priorité',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<Priorite>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        padding: WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 8),
                        ),
                      ),
                      segments: Priorite.values
                          .map(
                            (p) => ButtonSegment<Priorite>(
                              value: p,
                              label: Text(
                                p.libelle,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      selected: {_priorite},
                      onSelectionChanged: _enregistrementEnCours
                          ? null
                          : (nouveauSet) {
                              setState(() => _priorite = nouveauSet.first);
                            },
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Champ Échéance
                  Text(
                    'Échéance',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  FormField<DateTime?>(
                    initialValue: _dateChoisie,
                    validator: (_) {
                      if (_typeEcheance == 2) {
                        return 'Le service REST ne prend pas en charge les échéances hebdomadaires.';
                      }
                      if (_typeEcheance == 1) {
                        if (_dateChoisie == null) {
                          return 'Veuillez choisir une date.';
                        }
                        final dateRef = _aujourdhuiRef;
                        final dateChoisieCal = DateTime(
                          _dateChoisie!.year,
                          _dateChoisie!.month,
                          _dateChoisie!.day,
                        );
                        if (dateChoisieCal.isBefore(dateRef) &&
                            dateChoisieCal != _dateInitialeExistante) {
                          return 'La date ne peut pas être passée.';
                        }
                      }
                      return null;
                    },
                    builder: (field) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              ChoiceChip(
                                label: const Text('Aucune'),
                                selected: _typeEcheance == 0,
                                onSelected: _enregistrementEnCours
                                    ? null
                                    : (sel) {
                                        if (sel) {
                                          setState(() {
                                            _typeEcheance = 0;
                                          });
                                          field.didChange(null);
                                        }
                                      },
                              ),
                              ChoiceChip(
                                label: Text(
                                  _dateChoisie != null
                                      ? 'Le ${_dateChoisie!.day}/${_dateChoisie!.month}/${_dateChoisie!.year}'
                                      : 'Choisir une date',
                                ),
                                selected: _typeEcheance == 1,
                                onSelected: _enregistrementEnCours
                                    ? null
                                    : (sel) {
                                        if (sel) {
                                          _choisirDate().then((_) {
                                            if (mounted) {
                                              field.didChange(_dateChoisie);
                                            }
                                          });
                                        }
                                      },
                              ),
                              if (_typeEcheance == 2 &&
                                  _jourHebdoChoisi != null)
                                ChoiceChip(
                                  label: Text(
                                    libelleEcheance(
                                      Echeance.hebdomadaire(_jourHebdoChoisi!),
                                    ),
                                  ),
                                  selected: true,
                                  onSelected: (_) {},
                                ),
                              if (_typeEcheance == 1) ...[
                                IconButton(
                                  icon: const Icon(Icons.edit_calendar),
                                  tooltip: 'Changer la date',
                                  onPressed: _enregistrementEnCours
                                      ? null
                                      : () {
                                          _choisirDate().then((_) {
                                            if (mounted) {
                                              field.didChange(_dateChoisie);
                                            }
                                          });
                                        },
                                ),
                                IconButton(
                                  icon: const Icon(Icons.clear),
                                  tooltip: 'Supprimer l’échéance',
                                  onPressed: _enregistrementEnCours
                                      ? null
                                      : () {
                                          setState(() {
                                            _typeEcheance = 0;
                                            _dateChoisie = null;
                                          });
                                          field.didChange(null);
                                        },
                                ),
                              ],
                            ],
                          ),
                          if (field.hasError) ...[
                            const SizedBox(height: 6),
                            Text(
                              field.errorText!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 24),

                  // Champ Note
                  TextFormField(
                    controller: _noteController,
                    enabled: !_enregistrementEnCours,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Note (facultative)',
                      hintText: 'Détails, liens ou mémos...',
                      border: OutlineInputBorder(),
                    ),
                    validator: (valeur) {
                      final texte = (valeur ?? '').trim();
                      if (texte.length > 200) {
                        return 'La note ne doit pas dépasser 200 caractères.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 32),

                  // Bouton Enregistrer en bas
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _enregistrementEnCours ? null : _enregistrer,
                        icon: _enregistrementEnCours
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.save),
                        label: Text(
                          estModification ? 'Mettre à jour' : 'Créer la tâche',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
