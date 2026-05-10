# Troubleshooting PXE / FOG — 10 problèmes courants

> Auteur : Mohamed Chahid Echattioui (@fzazdbl)

---

## Problème 1 — Le client ne démarre pas en PXE (« PXE-E53: No Boot Filename Received »)

**Symptôme :** L'écran PXE s'affiche mais aucun fichier de boot n'est reçu.

**Causes possibles :**
- Options DHCP 66 (TFTP Server) ou 67 (Bootfile Name) manquantes
- Scope DHCP non activé

**Solution :**
```powershell
# Vérifier les options du scope
Get-DhcpServerv4OptionValue -ScopeId 192.168.1.0 | Where-Object { $_.OptionId -in 66,67 }

# Remettre les options
Set-DhcpServerv4OptionValue -ScopeId 192.168.1.0 -OptionId 66 -Value "192.168.1.10"
Set-DhcpServerv4OptionValue -ScopeId 192.168.1.0 -OptionId 67 -Value "undionly.kpxe"
```

Sur Linux, vérifier `/etc/dhcp/dhcpd.conf` :
```
next-server 192.168.1.10;
filename "undionly.kpxe";
```

---

## Problème 2 — « PXE-E32: TFTP open timeout » ou « Could not boot: Connection timed out »

**Symptôme :** Le fichier PXE est trouvé mais le téléchargement échoue.

**Causes possibles :**
- Service TFTP arrêté sur le serveur FOG
- Pare-feu bloquant le port UDP 69

**Solution :**
```bash
# Vérifier le service TFTP
systemctl status tftpd-hpa
systemctl restart tftpd-hpa

# Vérifier que le port 69 UDP est ouvert
ss -unlp | grep 69

# Ouvrir le pare-feu (UFW)
ufw allow 69/udp
ufw allow 80/tcp
ufw allow 111/tcp
ufw allow 2049/tcp
```

Vérifier que le fichier existe :
```bash
ls -la /tftpboot/undionly.kpxe
ls -la /tftpboot/ipxe.efi
```

---

## Problème 3 — Client UEFI reçoit `undionly.kpxe` au lieu de `ipxe.efi`

**Symptôme :** Les postes UEFI affichent une erreur de chargement ou bootent incorrectement.

**Cause :** Les vendor classes / policies DHCP ne sont pas configurées pour différencier BIOS et UEFI.

**Solution :**

Vérifier que les policies DHCP existent :
```powershell
Get-DhcpServerv4Policy -ScopeId 192.168.1.0
```

Relancer le script de configuration :
```powershell
.\Configure-DHCP.ps1 -ScopeID 192.168.1.0 ... -WhatIf
```

Alternative : activer le **ProxyDHCP FOG** dans l'interface web :
`FOG Configuration → FOG Settings → DHCP Settings → Enable ProxyDHCP = 1`

---

## Problème 4 — « ERROR: Could not find kernel image: fog.ipxe »

**Symptôme :** iPXE charge mais ne trouve pas le menu FOG.

**Causes possibles :**
- Service Apache arrêté
- Mauvaise adresse IP FOG dans la config iPXE
- Fichier `fog.ipxe` absent ou incorrect

**Solution :**
```bash
systemctl restart apache2

# Vérifier l'URL de fog.ipxe
cat /tftpboot/default.ipxe

# Tester l'accès HTTP au fichier FOG
curl http://192.168.1.10/fog/service/ipxe/boot.php
```

---

## Problème 5 — La capture d'image échoue avec « NFS Mount Failed »

**Symptôme :** La capture démarre puis plante sur le montage NFS.

**Causes possibles :**
- Service NFS arrêté
- Export NFS mal configuré
- Pare-feu bloquant les ports NFS

**Solution :**
```bash
# Vérifier le service NFS
systemctl status nfs-server
systemctl restart nfs-server

# Vérifier les exports
cat /etc/exports
showmount -e localhost

# L'export doit contenir /images
# Exemple : /images *(ro,sync,no_wdelay,no_subtree_check,insecure_locks,no_root_squash)

# Ouvrir les ports NFS
ufw allow 111/tcp
ufw allow 111/udp
ufw allow 2049/tcp
ufw allow 2049/udp
```

---

## Problème 6 — L'image déployée ne démarre pas (GRUB/bootloader manquant)

**Symptôme :** Le déploiement se termine avec succès mais le poste ne démarre pas.

**Causes possibles :**
- Type d'image incorrect (Full Disk vs Single Partition)
- UEFI/Secure Boot non géré
- MBR non restauré

**Solution :**

Dans l'interface FOG, vérifier le type d'image :
- **Single Disk - Resizable** : recommandé pour la plupart des cas
- **Multiple Partition Image - Not Resizable** : pour les disques avec partitions spéciales

Désactiver le Secure Boot dans le BIOS du client pendant le déploiement.

Recapturer l'image en désactivant BitLocker au préalable :
```cmd
manage-bde -off C:
```

---

## Problème 7 — « FOG Client » ne s'enregistre pas / ne se connecte pas

**Symptôme :** Le service FOG Client sur Windows ne contacte pas le serveur FOG.

**Causes possibles :**
- Mauvaise adresse IP FOG configurée dans le client
- Pare-feu Windows bloquant le port 80

**Solution :**
```cmd
# Vérifier le fichier de configuration FOG Client
notepad "C:\Program Files (x86)\FOG\fog.cfg"
# fog.serveraddress=192.168.1.10

# Ouvrir le port dans Windows Firewall
netsh advfirewall firewall add rule name="FOG Client" dir=out protocol=tcp remoteport=80 action=allow
```

Vérifier les logs :
```
C:\Program Files (x86)\FOG\log\FOGService.log
```

---

## Problème 8 — Lenteur extrême lors du déploiement

**Symptôme :** Le déploiement prend plusieurs heures pour une image de 20 Go.

**Causes possibles :**
- Réseau à 100 Mbps au lieu de 1 Gbps
- VLAN non configuré ou mauvais port switch
- Compression FOG non optimisée

**Solution :**

Vérifier la vitesse de liaison :
```bash
# Sur le serveur FOG
ethtool eth0 | grep Speed

# Sur un client (après boot PXE, depuis le shell FOG)
ethtool eth0
```

Optimiser les paramètres FOG :
```
FOG Configuration → FOG Settings → Multicast Settings
    → Multicast Interface = eth0
    → Multicast Max Sessions = 8
```

Activer le Multicast pour les groupes de postes identiques :
`Tasks → Multicast → Select Group`

---

## Problème 9 — Erreur MySQL / « Database connection failed »

**Symptôme :** L'interface web FOG affiche une erreur de base de données.

**Solution :**
```bash
# Vérifier MySQL
systemctl status mysql
systemctl restart mysql

# Vérifier la connexion
mysql -u fog -p fogdatabase
# Entrer le mot de passe (dans /opt/fog/.fogsettings)

# Si la base est corrompue, réparer
mysqlcheck -u root -p --auto-repair fogdatabase
```

Trouver le mot de passe MySQL de FOG :
```bash
cat /opt/fog/.fogsettings | grep -i password
```

---

## Problème 10 — Le menu iPXE s'affiche mais le kernel ne charge pas (« Kernel panic »)

**Symptôme :** Le menu PXE FOG s'affiche, la tâche est assignée, mais le kernel plante au démarrage.

**Causes possibles :**
- Architecture non correspondante (32 bits vs 64 bits)
- RAM insuffisante sur le client
- Corruption du noyau FOG

**Solution :**

Vérifier et mettre à jour le noyau FOG :
```bash
# Mettre à jour FOG
cd /opt/fogproject/bin
./installfog.sh
# Choisir "Update" dans le menu
```

Vérifier les paramètres du kernel dans l'interface FOG :
```
Hosts → Sélectionner le client → Advanced → Kernel Options
```

Ajouter `noapic nolapic` si le kernel plante sur du matériel ancien.

Pour les clients avec UEFI Secure Boot, désactiver Secure Boot dans le BIOS ou activer MOK enrollment.

---

## Commandes de diagnostic rapide

```bash
# État général des services FOG
for svc in apache2 mysql tftpd-hpa vsftpd nfs-server; do
    echo "--- $svc ---"
    systemctl is-active $svc
done

# Logs en temps réel
tail -f /opt/fog/log/fogstorage.log
tail -f /var/log/apache2/error.log

# Tester TFTP depuis le serveur lui-même
tftp localhost -c get undionly.kpxe /tmp/test.kpxe && echo "TFTP OK" || echo "TFTP FAILED"

# Tester l'interface web
curl -s http://localhost/fog/management/ | grep -q "FOG" && echo "Web OK" || echo "Web FAILED"
```

---

*Troubleshooting FOG 1.5.x — Mohamed Chahid Echattioui (@fzazdbl)*
