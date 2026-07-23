# Outils de contrôle

`front_contrast_audit.py` est un fichier source du projet. Il doit être ajouté
au dépôt Git avec le workflow `.github/workflows/ci.yml`.

Exécution locale :

```bash
python3 tool/front_contrast_audit.py
```

Le workflow contient également une copie de secours intégrée. Ainsi, un oubli
de ce fichier ne bloque plus la compilation, mais GitHub Actions affiche un
avertissement demandant de le remettre dans le dépôt.
