# Procédure d'installation FOG sur Debian 12/13

> Auteur : Mohamed Chahid Echattioui (@fzazdbl)

---

## Prérequis

| Élément | Recommandation |
|---------|---------------|
| OS | Debian 12 (Bookworm) ou Debian 13 (Trixie) |
| RAM | 2 Go minimum, 4 Go recommandé |
| Stockage | 50 Go+ (selon le nombre d'images) |
| Réseau | IP statique configurée, accès Internet pour l'installation |
| Accès | Root ou sudo |

---

## Étape 1 — Préparer le système Debian

### 1.1 Configurer une IP statique

```bash
nano /etc/network/interfaces
```

```
auto eth0
iface eth0 inet static
    address 192.168.1.10
    netmask 255.255.255.0
    gateway 192.168.1.1
    dns-nameservers 8.8.8.8 1.1.1.1
```

```bash
systemctl restart networking
```

### 1.2 Mettre à jour le système

```bash
apt update && apt upgrade -y
```

### 1.3 Installer les dépendances de base

```bash
apt install -y git curl wget net-tools
```

---

## Étape 2 — Télécharger et installer FOG

### 2.1 Cloner le dépôt officiel FOG

```bash
cd /opt
git clone https://github.com/FOGProject/fogproject.git
cd fogproject
```

> Pour une version spécifique, ajouter : `git checkout 1.5.10`

### 2.2 Lancer le script d'installation

```bash
cd bin
chmod +x installfog.sh
./installfog.sh
```

### 2.3 Répondre aux questions de l'installeur

| Question | Réponse recommandée |
|----------|---------------------|
| Type d'installation | `2` (Normal Server) |
| Interface réseau | `eth0` (ou votre interface) |
| Adresse IP du serveur | IP statique de votre serveur |
| Router / passerelle | IP de votre routeur |
| DNS | `8.8.8.8` ou votre DNS interne |
| DHCP sur ce serveur | `N` (si vous avez un serveur DHCP séparé) |
| Nom de domaine | Votre domaine (ex: `lab.local`) |
| Envoyer des infos anonymes | `N` |

### 2.4 Attendre la fin de l'installation

L'installation télécharge et configure automatiquement :
- Apache2 + PHP
- MySQL/MariaDB
- vsftpd (FTP)
- TFTP (tftpd-hpa)
- NFS
- FOGProject

---

## Étape 3 — Configuration post-installation

### 3.1 Initialiser la base de données

À la fin de l'installation, ouvrir dans un navigateur :

```
http://192.168.1.10/fog/management
```

Cliquer sur **Install/Upgrade Now** pour créer les tables MySQL.

### 3.2 Changer le mot de passe admin

Identifiants par défaut : `admin` / `password`

```
Management → Users → admin → Edit → Change Password
```

### 3.3 Vérifier les services FOG

```bash
systemctl status apache2
systemctl status mysql
systemctl status tftpd-hpa
systemctl status vsftpd
systemctl status nfs-server
```

Tous doivent être `active (running)`.

### 3.4 Vérifier les fichiers PXE

```bash
ls /tftpboot/
# Doit contenir : undionly.kpxe, ipxe.efi, default.ipxe, fog.ipxe
```

---

## Étape 4 — Configuration DHCP pour PXE

Si votre DHCP est sur Windows Server, utiliser le script `scripts/Configure-DHCP.ps1` :

```powershell
.\Configure-DHCP.ps1 `
    -ScopeID 192.168.1.0 `
    -StartRange 192.168.1.100 `
    -EndRange 192.168.1.200 `
    -Router 192.168.1.1 `
    -DNSServer 192.168.1.10 `
    -FOGServer 192.168.1.10
```

Pour un DHCP Linux (isc-dhcp-server), ajouter dans `/etc/dhcp/dhcpd.conf` :

```
next-server 192.168.1.10;
filename "undionly.kpxe";
```

Pour le support UEFI, activer **FOG comme proxy DHCP** via l'interface web :
`FOG Configuration → FOG Settings → DHCP Settings → Enable ProxyDHCP`

---

## Étape 5 — Premier déploiement (test)

### 5.1 Enregistrer un client

1. Booter le client en PXE
2. Choisir **Perform Full Host Registration and Inventory**
3. Renseigner le nom du poste et le groupe

### 5.2 Capturer une image

1. `Hosts` → Sélectionner le client → `Basic Tasks` → `Capture`
2. Choisir un nom et type d'image (Single Disk - Resizable recommandé)
3. Redémarrer le client en PXE → la capture démarre automatiquement

### 5.3 Déployer une image

1. `Hosts` → Sélectionner le client → `Basic Tasks` → `Deploy`
2. Sélectionner l'image à déployer
3. Redémarrer le client en PXE → le déploiement démarre automatiquement

---

## Structure des fichiers FOG importants

```
/var/www/html/fog/          ← Interface web
/opt/fog/                   ← Scripts FOG
/tftpboot/                  ← Fichiers PXE (undionly.kpxe, ipxe.efi)
/images/                    ← Stockage des images disque
/var/log/apache2/           ← Logs Apache
/opt/fog/log/               ← Logs FOG daemon
```

---

## Vérifications finales

```bash
# Tester TFTP depuis un client Linux
tftp 192.168.1.10 -c get undionly.kpxe

# Vérifier que NFS est exporté
showmount -e 192.168.1.10

# Vérifier les ports ouverts
ss -tlnp | grep -E "80|69|111|2049|21"
```

---

*Procédure rédigée pour FOG 1.5.x — Mohamed Chahid Echattioui (@fzazdbl)*
