# Correction CI — audit du contraste

## Erreur observée

```text
python3: can't open file '.../tool/front_contrast_audit.py': [Errno 2] No such file or directory
```

Le workflow GitHub Actions référençait un script absent du dépôt distant.
Le script était présent dans l'archive locale, ce qui indique qu'il n'avait pas
été ajouté ou validé lors de l'envoi vers GitHub.

## Corrections appliquées

1. Conservation de `tool/front_contrast_audit.py` dans le projet.
2. Ajout d'exceptions explicites dans `.gitignore` afin que le dossier `tool/`
   et le script restent suivis par Git.
3. Ajout de `.gitattributes` pour stabiliser les fins de ligne sous Linux,
   Windows et GitHub Actions.
4. Modification du workflow `.github/workflows/ci.yml` :
   - le script externe est utilisé lorsqu'il est présent ;
   - s'il est absent, un audit Python équivalent intégré au workflow est lancé ;
   - la compilation n'est donc plus bloquée par l'absence matérielle du fichier ;
   - les vraies erreurs de contraste continuent à faire échouer la CI.
5. Ajout de `tool/README.md` avec la commande d'exécution locale.

## Fichiers à pousser sur GitHub

Au minimum :

- `.github/workflows/ci.yml`
- `.gitignore`
- `.gitattributes`
- `tool/front_contrast_audit.py`
- `tool/README.md`

## Commandes Git recommandées

```bash
git add .github/workflows/ci.yml .gitignore .gitattributes tool/
git commit -m "Fix CI front contrast audit"
git push origin main
```
