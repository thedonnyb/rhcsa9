#!/bin/bash
# Run as root on server1 or server2:  bash check.sh
# Writes "Task N: +1" or "Task N: -1" to ./check.txt and echoes correct/incorrect.
OUT=./check.txt; : > "$OUT"
NFS=192.168.55.47
if ip -4 addr | grep -q '192\.168\.55\.71/'; then SRV=1
elif ip -4 addr | grep -q '192\.168\.55\.72/'; then SRV=2
elif [[ $(hostname) == *server1* ]]; then SRV=1; else SRV=2; fi
if [ $SRV = 1 ]; then ME4=192.168.55.71; ME6=2002:fe60:def0::55; OTHER=192.168.55.72; HN=rhcsa9-server1
else ME4=192.168.55.72; ME6=2002:fe60:def0::56; OTHER=192.168.55.71; HN=rhcsa9-server2; fi

SSHO="-o BatchMode=yes -o StrictHostKeyChecking=no -o ConnectTimeout=5"

run(){ local n=$1 s=$2
  [[ $s == b || $s == $SRV ]] || return
  if ( "t$n" ) >/dev/null 2>&1; then echo "Task $n: +1" >>"$OUT"; echo "Task $n correct"
  else echo "Task $n: -1" >>"$OUT"; echo "Task $n incorrect"; fi; }

# ---------- helpers ----------
pw(){ local h s; h=$(getent shadow "$1" | cut -d: -f2); s=${h%\$*}; s=${s##*\$}
  [ "$(openssl passwd -6 -salt "$s" "$2")" = "$h" ]; }
fst(){ grep -Eq "^[^#]*[[:space:]]$1[[:space:]]" /etc/fstab && findmnt -n "$1" >/dev/null; }
mb(){ awk '{print int($1)}'; }
usr(){ local u uid g x h
  while read -r u uid g; do
    [ "$(id -u $u)" = "$uid" ] || return 1
    for x in ${g//,/ }; do id -nG $u | tr ' ' '\n' | grep -qx $x || return 1; done
    h=$(getent passwd $u | cut -d: -f6)
    if [ $u = cindy ]; then [ "$h" != "/mnt/autofs_home/$u" ] || return 1
    else [ "$h" = "/mnt/autofs_home/$u" ] || return 1; fi
  done <<EOF
manny 1010 dba_admin,dba_managers,dba_staff
moe 1011 dba_admin,dba_staff
jack 1012 dba_intern,dba_staff
marcia 1013 it_staff,it_managers
jan 1014 dba_admin,dba_staff
cindy 1015 dba_intern,dba_staff
EOF
}
nfsd(){ local d=/mnt/$1
  grep -Eq "^[^#]*$NFS:/export/$1[[:space:]]+$d[[:space:]]+nfs" /etc/fstab && findmnt -n $d >/dev/null &&
  [ "$(stat -c %U $d)" = "$2" ] && [ "$(stat -c %G $d)" = "$3" ] && [ "$(stat -c %a $d)" = 3770 ]; }
asc(){ su - cindy -c "$1"; }

# ---------- tasks ----------
t1(){ pw root password && [ "$(systemctl get-default)" = multi-user.target ]; }
t2(){ [ "$(hostname)" = $HN ] && ip -4 addr | grep -q "$ME4/24" && ip -6 addr | grep -qi "$ME6/64" &&
  ip route | grep -q '^default via 192.168.55.1' && grep -q 8.8.8.8 /etc/resolv.conf; }
t3(){ systemctl is-enabled -q NetworkManager && systemctl is-active -q NetworkManager; }
t4(){ sshd -T | grep -qi '^permitrootlogin yes'; }
t5(){ ssh $SSHO root@$OTHER true; }
t6(){ grep -rqs "$NFS/repo/BaseOS" /etc/yum.repos.d && grep -rqs "$NFS/repo/AppStream" /etc/yum.repos.d && dnf -q repolist; }
t7(){ t6; }
t8(){ systemctl is-active -q autofs && systemctl is-enabled -q autofs &&
  grep -rqs '/mnt/autofs_home' /etc/auto.master /etc/auto.master.d &&
  grep -rqs "$NFS:/export/home" /etc/auto.* /etc/auto.master.d; }
t9(){ grep -rqsE '^[[:space:]]*umask[[:space:]]+0?06\b' /etc/profile /etc/bashrc /etc/profile.d/; }
t10(){ grep -Eq '^[[:space:]]*PASS_MAX_DAYS[[:space:]]+60' /etc/login.defs &&
  { grep -Eq '^[[:space:]]*minlen[[:space:]]*=[[:space:]]*8' /etc/security/pwquality.conf ||
    grep -Eq '^[[:space:]]*PASS_MIN_LEN[[:space:]]+8' /etc/login.defs; }; }
t11(){ usr && grep -rqs useradd /root --include=*.sh; }
t12(){ t11; }
t13(){ local u; for u in manny moe jack marcia jan cindy; do pw $u dbapass || return 1; done; }
t14(){ grep -rqsE 'Cmnd_Alias[[:space:]]+MESSAGES[[:space:]]*=[[:space:]]*/bin/tail[[:space:]]+-f[[:space:]]+/var/log/messages' /etc/sudoers /etc/sudoers.d; }
t15(){ local o u
  sudo -l -U manny | grep -q '(ALL.*) ALL' || return 1
  for u in moe jan; do o=$(sudo -l -U $u)
    grep -q systemctl <<<"$o" && grep -Eq 'dnf|yum|rpm' <<<"$o" && grep -Eq 'kill|top|nice' <<<"$o" || return 1
    grep -q '(ALL.*) ALL' <<<"$o" && return 1
  done
  for u in jack cindy; do o=$(sudo -l -U $u)
    grep -q '/bin/tail -f /var/log/messages' <<<"$o" || return 1
    grep -q '(ALL.*) ALL' <<<"$o" && return 1
  done; return 0; }
t16(){ local u; for u in manny moe jack marcia jan cindy; do [ "$(su - $u -c 'id -un' 2>/dev/null | tail -1)" = $u ] || return 1; done; }
t17(){ tar -tzf /archives/etc_archive.tar.gz | grep -q 'etc/'; }
t18(){ command -v star >/dev/null && bzip2 -t /archives/doc_archive.star.bz2 &&
  bzip2 -dc /archives/doc_archive.star.bz2 | star -t f=- 2>&1 | grep -q 'usr/share/doc'; }
t19(){ [ -f /links/file01 ] && [ -L /links/file02 ] && [ "$(readlink -f /links/file02)" = /links/file01 ] &&
  [ -f /links/file03 ] && [ ! -L /links/file03 ] && [ /links/file03 -ef /links/file01 ]; }
t20(){ [ -s /root/suid.txt ] && grep -q '/usr/bin/passwd' /root/suid.txt; }
t21(){ local f; [ -d /largefiles ] || return 1
  for f in $(find /etc -type f -size +3M 2>/dev/null); do [ -e "/largefiles/$(basename $f)" ] || return 1; done; return 0; }
t22(){ nfsd dba_files manny dba_staff; }
t23(){ nfsd it_files marcia it_staff; }
t24(){ local j
  grep -q 'This task was easy!' /coolfiles/at_job.txt 2>/dev/null && return 0
  for j in $(atq | awk '{print $1}'); do at -c $j | grep -q 'at_job.txt' && return 0; done; return 1; }
t25(){ { crontab -l; cat /etc/crontab /etc/cron.d/*; } 2>/dev/null |
  grep -E '^[[:space:]]*0[[:space:]]+15[[:space:]]+\*[[:space:]]+\*[[:space:]]+(2|[Tt]ue)' |
  grep 'pass this test' | grep -q /var/log/messages; }
t26(){ local f=/root/awesome.sh; [ -f $f ] || f=/awesome.sh; [ -f $f ] || return 1
  n(){ bash $f "$@" 2>&1 | sed "s/’/'/g"; }
  [ "$(n me)" = "Yes, I'm awesome." ] && [ "$(n them)" = "Okay, they are awesome." ] &&
  [ "$(n)" = "Usage ./awesome.sh me|them" ] && [ "$(n foo)" = "Usage ./awesome.sh me|them" ]; }
t27(){ systemctl is-active -q httpd && systemctl is-enabled -q httpd && curl -sf -o /dev/null http://localhost &&
  ssh $SSHO root@$OTHER "curl -sf -o /dev/null http://$ME4"; }
t28(){ [ "$(getenforce)" = Permissive ] && grep -Eq '^SELINUX=permissive' /etc/selinux/config; }
t29(){ grep -Eq '^GRUB_TIMEOUT=10$' /etc/default/grub && grep -Eq '^GRUB_TIMEOUT_STYLE=hidden' /etc/default/grub &&
  grep -Eq '^GRUB_CMDLINE_LINUX=".*quiet"$' /etc/default/grub &&
  grep -qs 'timeout=10' /boot/grub2/grub.cfg /boot/efi/EFI/redhat/grub.cfg; }
t30(){ grep -Eq '^(pool|server)[[:space:]]+us\.pool\.ntp\.org' /etc/chrony.conf && systemctl is-active -q chronyd && systemctl is-enabled -q chronyd; }
t31(){ [ -d /var/log/journal ]; }
t32(){ local s; s=$(vgs --noheadings --units m --nosuffix -o vg_size platforms_vg | mb)
  [ "$s" -ge 2000 ] && [ "$s" -le 2100 ] && pvs --noheadings -o pv_name,vg_name | grep platforms_vg | grep -q /dev/sdb; }
t33(){ lvs platforms_vg/platforms_lv && [ "$(blkid -o value -s TYPE /dev/platforms_vg/platforms_lv)" = ext4 ]; }
t34(){ fst /mnt/platforms_lv && findmnt -n -o SOURCE /mnt/platforms_lv | grep -q platforms; }
t35(){ local s; s=$(lvs --noheadings --units m --nosuffix -o lv_size platforms_vg/platforms_lv | mb)
  [ "$s" -ge 990 ] && [ "$s" -le 1100 ] && [ "$(df -m --output=size /mnt/platforms_lv | tail -1 | tr -d ' ')" -ge 900 ]; }
t36(){ swapon --noheadings --raw --bytes --show=NAME,SIZE |
  awk '$1 ~ /^\/dev\/sdb/ && $2>=480*1048576 && $2<=525*1048576 {f=1} END{exit !f}' &&
  grep -Eq '^[^#]*[[:space:]]swap[[:space:]]' /etc/fstab; }
t37(){ pvs --noheadings -o pv_name,vg_name | grep networks_vg | grep -q /dev/sdb; }
t38(){ [ "$(vgs --noheadings --units m --nosuffix -o vg_extent_size networks_vg | mb)" = 8 ] &&
  [ "$(lvs --noheadings --units m --nosuffix -o lv_size networks_vg/networks_lv | mb)" = 600 ] &&
  [ "$(blkid -o value -s TYPE /dev/networks_vg/networks_lv)" = vfat ] && fst /mnt/networks_lv; }
t39(){ local s; pvs --noheadings -o pv_name,vg_name | grep thin_vg | grep -q /dev/sdc &&
  lvs --noheadings -o lv_layout thin_vg/thin_pool | grep -q pool &&
  s=$(lvs --noheadings --units g --nosuffix -o lv_size thin_vg/thin_vol | mb) && [ "$s" -ge 5000 ] &&
  [ "$(blkid -o value -s TYPE /dev/thin_vg/thin_vol)" = xfs ] && fst /mnt/thin_vol; }
t40(){ local a; a=$(tuned-adm active); grep -q powersave <<<"$a" && grep -q virtual-guest <<<"$a"; }
t41(){ command -v stress-ng >/dev/null && ! pgrep stress-ng >/dev/null; }
t42(){ asc 'podman images --format "{{.Repository}}:{{.Tag}}"' | grep -q web_image; }
t43(){ asc 'podman ps --format "{{.Names}}"' | grep -qx cindy_web && asc 'podman port cindy_web' | grep -q 8000 &&
  curl -sf http://localhost:8000 | grep -q "Welcome to Cindy's Web Server!" && [ -d /home/cindy/web_files ] &&
  ls /home/cindy/.config/systemd/user/default.target.wants 2>/dev/null | grep -q cindy_web; }

# scope per task: 1=server1 2=server2 b=both
S=(x 2 b b b b 1 2 b b b 1 2 b b b b 1 1 1 1 1 b b 1 1 1 1 2 1 b b 2 2 2 2 2 2 2 2 1 1 1 1)
for n in $(seq 1 43); do run $n ${S[$n]}; done
