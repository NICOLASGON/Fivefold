# Certificats racines

`ca-bundle.crt` est la liste des autorités de certification de **Mozilla**, extraite au format PEM par le projet
**curl** : https://curl.se/docs/caextract.html. Elle est publiée sous licence **MPL 2.0**
(https://www.mozilla.org/MPL/2.0/), fichier repris tel quel.

La mise à jour du jeu (`scripts/updater.gd`) s'en sert pour joindre GitHub quand les racines du système n'y
suffisent pas. À renouveler de temps en temps depuis la même page.
