import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mes_taches/donnees/depot_taches.dart';
import 'package:mes_taches/donnees/erreurs.dart';
import 'package:mes_taches/ecrans/ecran_detail.dart';
import 'package:mes_taches/ecrans/ecran_formulaire.dart';
import 'package:mes_taches/etat/taches_vm.dart';
import 'package:mes_taches/modele/taches.dart';
import 'package:provider/provider.dart';

import 'faux_depot.dart';

void main() {
  final dateFixe = DateTime(2026, 11, 21, 10, 0);

  group('B2 & D2 · Quatre états de l’écran de liste et bouton Réessayer', () {
    testWidgets(
      'affiche l’indicateur de chargement pendant la lecture puis la liste des tâches',
      (tester) async {
        final completer = Completer<List<Tache>>();
        final depot = FauxDepot()..surLireTaches = () => completer.future;

        await tester.pumpWidget(
          construireApplicationTest(depot: depot, aujourdhui: dateFixe),
        );

        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        completer.complete(creerTachesReference());
        await tester.pumpAndSettle();

        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('Installer Flutter'), findsOneWidget);
        expect(find.text('5 à faire'), findsOneWidget);
      },
    );

    testWidgets(
      'D2 : état d’erreur affiche le message et le bouton « Réessayer » qui recharge la liste',
      (tester) async {
        final depot = FauxDepot()
          ..erreurLecture = const ErreurTransport('Serveur arrêté');

        await tester.pumpWidget(
          construireApplicationTest(depot: depot, aujourdhui: dateFixe),
        );
        await tester.pump();

        expect(find.textContaining('injoignable'), findsOneWidget);
        expect(find.text('Réessayer'), findsOneWidget);
        expect(depot.appelsLecture, 1);

        // Le service redevient disponible : clic sur « Réessayer »
        depot.erreurLecture = null;
        await tester.tap(find.text('Réessayer'));
        await tester.pumpAndSettle();

        expect(depot.appelsLecture, 2);
        expect(find.text('Installer Flutter'), findsOneWidget);
        expect(find.text('5 à faire'), findsOneWidget);
      },
    );

    testWidgets(
      'Bonus E1 : l’interface affiche la progression des réessais automatiques',
      (tester) async {
        final attenteReessai = Completer<void>();
        final depot = FauxDepot()
          ..erreurLecture = const ErreurPanneServeur(500, 'panne');

        await tester.pumpWidget(
          construireApplicationTest(
            depot: depot,
            aujourdhui: dateFixe,
            maxReessais: 3,
            attendre: (_) => attenteReessai.future,
          ),
        );
        await tester.pump();

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.text('Nouvelle tentative (1/3)…'), findsOneWidget);

        // Le réessai suivant réussit
        depot.erreurLecture = null;
        attenteReessai.complete();
        await tester.pumpAndSettle();

        expect(find.text('Installer Flutter'), findsOneWidget);
      },
    );
  });

  group('B3, C1, C2, C3 · Opérations REST et source de vérité partagée', () {
    testWidgets(
      'C2 : cocher puis décocher une tâche dans la liste met à jour le compteur global après confirmation',
      (tester) async {
        await tester.pumpWidget(
          construireApplicationTest(aujourdhui: dateFixe),
        );
        await tester.pumpAndSettle();

        expect(find.text('5 à faire'), findsOneWidget);

        final deuxiemeCheckbox = find.byType(Checkbox).at(1);
        await tester.tap(deuxiemeCheckbox);
        await tester.pumpAndSettle();

        expect(find.text('4 à faire'), findsOneWidget);

        await tester.tap(deuxiemeCheckbox);
        await tester.pumpAndSettle();

        expect(find.text('5 à faire'), findsOneWidget);
      },
    );

    testWidgets(
      'B3 : basculer entre Toutes, À faire et Faites filtre la liste en conservant le compteur global',
      (tester) async {
        await tester.pumpWidget(
          construireApplicationTest(aujourdhui: dateFixe),
        );
        await tester.pumpAndSettle();

        expect(find.text('5 à faire'), findsOneWidget);

        await tester.tap(find.text('À faire'));
        await tester.pumpAndSettle();

        expect(find.text('5 à faire'), findsOneWidget);
        expect(find.text('Installer Flutter'), findsNothing);
        expect(find.text('Relire le CM 01'), findsOneWidget);

        await tester.tap(find.text('Faites'));
        await tester.pumpAndSettle();

        expect(find.text('5 à faire'), findsOneWidget);
        expect(find.text('Installer Flutter'), findsOneWidget);
        expect(find.text('Relire le CM 01'), findsNothing);

        await tester.tap(find.text('Toutes'));
        await tester.pumpAndSettle();

        expect(find.text('Installer Flutter'), findsOneWidget);
        expect(find.text('Relire le CM 01'), findsOneWidget);
      },
    );

    testWidgets(
      'Point de contrôle C2 : avec filtre À faire, cocher depuis le détail met à jour le détail, le compteur et retire la tâche de À faire ; un échec affiche une SnackBar',
      (tester) async {
        final depot = FauxDepot();
        await tester.pumpWidget(
          construireApplicationTest(depot: depot, aujourdhui: dateFixe),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('À faire'));
        await tester.pumpAndSettle();
        expect(find.text('5 à faire'), findsOneWidget);

        await tester.tap(find.text('Faire les courses'));
        await tester.pumpAndSettle();

        expect(find.text('Détail de la tâche'), findsOneWidget);
        expect(find.text('pain, lait, café'), findsOneWidget);

        // 1) Échec simulé du serveur : la tâche reste « À faire » et une SnackBar apparaît
        depot.erreurRemplacement = const ErreurPanneServeur(
          500,
          'panne simulée du serveur',
        );
        await tester.tap(find.text('Marquer comme faite'));
        await tester.pump();

        expect(find.textContaining('500'), findsOneWidget);
        expect(find.text('Marquer comme faite'), findsOneWidget);

        // 2) Succès : le détail se met immédiatement à jour (« Marquer à faire »)
        depot.erreurRemplacement = null;
        await tester.tap(find.text('Marquer comme faite'));
        await tester.pumpAndSettle();

        expect(find.text('Marquer à faire'), findsOneWidget);

        // Retour à la liste filtrée « À faire » : la tâche l'a quittée et le compteur vaut 4
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        expect(find.text('Faire les courses'), findsNothing);
        expect(find.text('4 à faire'), findsOneWidget);

        await tester.tap(find.text('Faites'));
        await tester.pumpAndSettle();
        expect(find.text('Faire les courses'), findsOneWidget);
      },
    );

    testWidgets(
      'Validation locale du formulaire : soumettre des champs invalides affiche les erreurs et bloque l’envoi',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(home: EcranFormulaire(dateReference: dateFixe)),
        );
        await tester.pumpAndSettle();

        final boutonEnregistrer = find.text('Enregistrer');
        final champTitre = find.byType(TextFormField).first;

        await tester.enterText(champTitre, '    ');
        await tester.tap(boutonEnregistrer);
        await tester.pumpAndSettle();
        expect(find.text('Le titre est obligatoire.'), findsOneWidget);

        await tester.enterText(champTitre, 'A' * 61);
        await tester.tap(boutonEnregistrer);
        await tester.pumpAndSettle();
        expect(
          find.text('Le titre ne doit pas dépasser 60 caractères.'),
          findsOneWidget,
        );

        await tester.enterText(champTitre, 'Titre valide');
        final champNote = find.byType(TextFormField).last;
        await tester.enterText(champNote, 'B' * 201);
        await tester.tap(boutonEnregistrer);
        await tester.pumpAndSettle();
        expect(
          find.text('La note ne doit pas dépasser 200 caractères.'),
          findsOneWidget,
        );
        expect(find.text('Nouvelle tâche'), findsOneWidget);
      },
    );

    testWidgets(
      'C1 : création refusée (400) garde le formulaire ouvert avec ses saisies et affiche le message ; création acceptée ajoute la tâche du service',
      (tester) async {
        final depot = FauxDepot();
        await tester.pumpWidget(
          construireApplicationTest(depot: depot, aujourdhui: dateFixe),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();

        final champTitre = find.byType(TextFormField).first;
        await tester.enterText(champTitre, '  Préparer le TP 2  ');

        // 1) Refus 400 du service
        depot.erreurCreation = const ErreurRefus(
          400,
          'refus simulé par le service',
        );
        await tester.tap(find.text('Enregistrer'));
        await tester.pump();

        // Le formulaire est toujours ouvert, la saisie est intacte et le message est affiché
        expect(find.text('Nouvelle tâche'), findsOneWidget);
        expect(find.text('  Préparer le TP 2  '), findsOneWidget);
        expect(
          find.textContaining('refus simulé par le service'),
          findsOneWidget,
        );

        // 2) Succès 201
        depot.erreurCreation = null;
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();

        expect(find.text('Nouvelle tâche'), findsNothing);
        expect(find.text('6 à faire'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Préparer le TP 2'), 200);
        expect(find.text('Préparer le TP 2'), findsOneWidget);
      },
    );

    testWidgets(
      'C3 : suppression par glissement laisse la tâche en place si le service échoue, et la retire après confirmation 204',
      (tester) async {
        final depot = FauxDepot();
        await tester.pumpWidget(
          construireApplicationTest(depot: depot, aujourdhui: dateFixe),
        );
        await tester.pumpAndSettle();

        // 1) Échec de suppression : la tâche reste dans la liste et une SnackBar s'affiche
        depot.erreurSuppression = const ErreurPanneServeur(500, 'panne');
        await tester.drag(find.text('Relire le CM 01'), const Offset(-500, 0));
        await tester.pumpAndSettle();

        expect(find.text('Relire le CM 01'), findsOneWidget);
        expect(find.text('5 à faire'), findsOneWidget);
        expect(find.textContaining('500'), findsOneWidget);

        // 2) Succès 204 : la tâche disparaît
        depot.erreurSuppression = null;
        await tester.drag(find.text('Relire le CM 01'), const Offset(-500, 0));
        await tester.pumpAndSettle();

        expect(find.text('Relire le CM 01'), findsNothing);
        expect(find.text('4 à faire'), findsOneWidget);
      },
    );
  });

  group('Bonus E2, E3 & mise en page adaptative', () {
    testWidgets(
      'Bonus E2 : en mode optimiste, la case se coche immédiatement puis revient en arrière avec SnackBar si le service échoue',
      (tester) async {
        final completer = Completer<Tache>();
        final depot = FauxDepot()..surRemplacerTache = (_) => completer.future;

        await tester.pumpWidget(
          construireApplicationTest(
            depot: depot,
            aujourdhui: dateFixe,
            modeOptimiste: true,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('5 à faire'), findsOneWidget);

        // Cocher t2 : mise à jour optimiste immédiate avant la réponse du service
        await tester.tap(find.byType(Checkbox).at(1));
        await tester.pump();
        expect(find.text('4 à faire'), findsOneWidget);

        // Le service échoue -> retour arrière à 5 à faire + SnackBar
        completer.completeError(const ErreurPanneServeur(500, 'panne'));
        await tester.pump();
        expect(find.text('5 à faire'), findsOneWidget);
        expect(find.textContaining('restauré'), findsOneWidget);
      },
    );

    testWidgets(
      'Bonus E3 : modifier une tâche depuis le détail remplace la tâche via PUT en gardant le même id',
      (tester) async {
        final depot = FauxDepot();
        await tester.pumpWidget(
          construireApplicationTest(depot: depot, aujourdhui: dateFixe),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Relire le CM 01'));
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(OutlinedButton, 'Modifier'));
        await tester.pumpAndSettle();

        expect(find.text('Modifier la tâche'), findsOneWidget);

        final champTitre = find.byType(TextFormField).first;
        await tester.enterText(champTitre, 'Relire le CM 01 et CM 02');
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();

        expect(depot.appelsRemplacement, 1);
        expect(find.text('Relire le CM 01 et CM 02'), findsOneWidget);

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        expect(find.text('Relire le CM 01 et CM 02'), findsOneWidget);
        expect(find.text('5 à faire'), findsOneWidget);
      },
    );

    testWidgets('Trier par Échéance affiche les en-têtes de regroupement', (
      tester,
    ) async {
      await tester.pumpWidget(construireApplicationTest(aujourdhui: dateFixe));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.sort));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Échéance'));
      await tester.pumpAndSettle();

      expect(find.text('En retard'), findsOneWidget);
      expect(find.text('Datées'), findsOneWidget);
      expect(find.text('Sans échéance'), findsOneWidget);
    });

    testWidgets(
      'Master-Detail sur grand écran (>= 840 px) affiche liste et détail côte à côte à partir de la même source de vérité',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 768);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          construireApplicationTest(aujourdhui: dateFixe),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Sélectionnez une tâche pour voir ses détails'),
          findsOneWidget,
        );

        await tester.tap(find.text('Faire les courses'));
        await tester.pumpAndSettle();

        expect(
          find.text('Sélectionnez une tâche pour voir ses détails'),
          findsNothing,
        );
        expect(find.text('pain, lait, café'), findsOneWidget);
        expect(find.text('Priorité basse'), findsOneWidget);

        await tester.tap(find.text('Marquer comme faite'));
        await tester.pumpAndSettle();

        expect(find.text('4 à faire'), findsOneWidget);
      },
    );

    testWidgets(
      'Aucun débordement (RenderFlex overflow) entre 360 px et 1280 px de large',
      (tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final largeur in [360.0, 480.0, 720.0, 840.0, 1024.0, 1280.0]) {
          tester.view.physicalSize = Size(largeur, 800);
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            construireApplicationTest(aujourdhui: dateFixe),
          );
          await tester.pumpAndSettle();

          expect(
            tester.takeException(),
            isNull,
            reason: 'Débordement détecté pour largeur $largeur px',
          );
        }
      },
    );

    testWidgets(
      'Aucun débordement à 360 px et 1280 px sur EcranDetail (titre long) et EcranFormulaire (avec date)',
      (tester) async {
        final tacheLongue = Tache(
          id: 't_long',
          titre: 'A' * 60,
          priorite: Priorite.haute,
          echeance: Echeance.date(DateTime(2026, 11, 25)),
          note: 'Une note de test suffisamment longue pour tester le rendu.',
        );

        final depot = FauxDepot(initiales: [tacheLongue]);
        final vm = TachesViewModel(depot: depot, maxReessais: 0);
        await vm.charger();

        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final largeur in [360.0, 1280.0]) {
          tester.view.physicalSize = Size(largeur, 800);
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            MultiProvider(
              providers: [
                Provider<DepotTaches>.value(value: depot),
                ChangeNotifierProvider<TachesViewModel>.value(value: vm),
              ],
              child: MaterialApp(
                home: EcranDetail(idTache: 't_long', aujourdhui: dateFixe),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: 'Débordement sur EcranDetail à $largeur px',
          );

          await tester.pumpWidget(
            MultiProvider(
              providers: [
                Provider<DepotTaches>.value(value: depot),
                ChangeNotifierProvider<TachesViewModel>.value(value: vm),
              ],
              child: MaterialApp(
                home: EcranFormulaire(
                  tacheExistante: tacheLongue,
                  dateReference: dateFixe,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: 'Débordement sur EcranFormulaire à $largeur px',
          );
        }
      },
    );
  });
}
