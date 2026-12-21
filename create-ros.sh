#!/bin/bash

trap 'START=; rm -f /var/lib/pacman/db.lck; exit 1' EXIT SIGINT

. DATA
cmdline_txt="\
root=$PARTID_R rw rootwait plymouth.enable=0 dwc_otg.lpm_enable=0 fsck.repair=yes isolcpus=3 console=tty3 \
quiet loglevel=0 logo.nologo vt.global_cursor_default=0
"
config_txt="\
disable_overscan=1
disable_splash=1
dtparam=audio=on
dtparam=sd_poll_once=on
hdmi_force_hotplug=1
max_usb_current=1
usb_max_current_enable=1
"

. common.sh

dir_config=/tmp/config
dir_hooks=/etc/pacman.d/hooks
dir_systemd=/etc/systemd/system
file_mirrorlist=/etc/pacman.d/mirrorlist

packages="\
alsaequal alsa-utils audiocd-meta cava cronie dosfstools dtc evtest
gcc gifsicle hdparm hfsprogs imagemagick inetutils iwd jq kid3-common
lcdchar libgpiod linux-rpi mmc-utils mpc mpd mpd_oled nfs-utils nginx-mainline nss-mdns
parted php-fpm pkgconf python-smbus2 python-websockets
raspberrypi-utils sudo udevil websocat wget xorg-xset"

upgrade_install() {
	[[ ! $START ]] && return
#..............................................................................
#                                                           fix: debian standard - /boot/... exists
	pacman -Syyu --noconfirm --needed $packages $FEATURES --overwrite '/boot/*'
	if [[ $? != 0 ]]; then
		if (( $( wc -l < $file_mirrorlist ) == 1 )); then
			mv /tmp/mirrorlist $file_mirrorlist
#............................
			dialog.error_exit '\Z1All package servers\Zn not responsive.'
#------------------------------------------------------------------------------
		fi
		sed -i '1 d' $file_mirrorlist
		bar Package server: $( awk -F'[ $]' 'NR==1 {print $3}' $file_mirrorlist )
		sleep 1
		upgrade_install
	fi
}

#............................
dialog.splash r A u d i o
#............................
banner Initialize Arch Linux ARM
pacman-key --init
pacman-key --populate archlinuxarm
systemctl restart systemd-timesyncd # force time sync
systemctl start systemd-random-seed # fill entropy pool (fix - kernel entropy pool is not initialized)
#............................
banner Upgrade and Install Packagesfind -L $dirwebradio -type f -name data | wc -l
for n in amdgpu broadcom intel liquidio marvell mellanox nfp nvidia qcom qlogic radeon linux-aarch64 linux-firmware uboot-raspberrypi; do
	[[ ${n:0:1} != [lu] ]] && n="linux-firmware-$n"
	pacman -Qq $n &> /dev/null && remove+="$n "
done
[[ $remove ]] && pacman -Rdd --noconfirm $remove
# add +R repo
if ! grep -q '^\[+R\]' /etc/pacman.conf; then
	rm -rf /usr/share/{doc,info,man}/*
	sed -i -E -e 's|^#*(NoExtract *=)|\1 usr/share/doc/* usr/share/gtk-doc/* usr/share/help/* usr/share/info/* usr/share/man/*|
' -e '/community/,/^$/ d
' -e '/aur/,/^$/ d
' -e '/core/ i\
[+R]\
SigLevel = Optional TrustAll\
Server = https://rern.github.io/$arch\
' /etc/pacman.conf
fi
cp $file_mirrorlist /tmp
# initramfs disable
mkdir -p $dir_hooks
for f in linux-rpi mkinitcpio-install; do
	ln -sf /dev/null $dir_hooks/90-$f.hook
done
upgrade_install
pacman -Rdd --noconfirm vapoursynth # no use for video
#............................
banner r A u d i o
for repo in rAudio rAudio-assets rOS; do
	case $repo in
		rAudio )        d_f=tags/$RELEASE;;
		rAudio-assets ) d_f=heads/main;;
		rOS )           d_f=heads/$BRANCH;;
	esac
	curl -sL https://github.com/rern/$repo/archive/refs/$d_f.tar.gz \
		| bsdtar xvf - --strip-components=1 -C / 2>&1 \
		| grep '/.*/'
done
find / -maxdepth 1 -type f -delete
# default dirs
. /srv/http/bash/settings/system-datadefault.sh
[[ -e /boot/kernel8.img ]] && arch=aarch64 || arch=armv7h
mv $dirbash/status{.$arch,}
rm $dirbash/status.{a*,sh}
echo $RELEASE > $diraddons/r1
mv "$dirwebradio/Radio Paradise - Beyond"{,...}
# alsa
control=$( amixer scontrols | cut -d"'" -f2 )
amixer -Mq sset "$control" 30
# bluetooth
if [[ -e /bin/bluetoothctl ]]; then
	sed -i 's/#*\(AlwaysPairable *=\).*/\1 true/' /etc/bluetooth/main.conf
else
	rm -rf $dir_systemd/{bluealsa,bluetooth}.service.d
	rm -f $dir_systemd/blue*
fi
# camilladsp
if [[ -e /bin/camilladsp ]]; then
	sed -i '/^CONFIG/ s|etc|srv/http/data|' /etc/default/camilladsp
	sed -i -E -e 's/(volume_ramp_time:).*/\1 0.0/
' -e '/  Volume:/,/type: Volume/ d
' -e '/- Volume/ d
' /etc/camilladsp/configs/camilladsp.yml
else
	rm -f $dirmpdconf/conf/camilladsp.conf
fi
# cava
mkdir -p /root/.config
ln -s /etc/cava.conf /root/.config/
echo VISUAL=nano >> /etc/environment
# firefox
if [[ -e /bin/firefox ]]; then
	disable=getty@tty1
	enable='bootsplash localbrowser'
	echo MOZ_USE_XINPUT2 DEFAULT=1 >> /etc/security/pam_env.conf # fix touch scroll
	chmod 775 /etc/X11/xorg.conf.d                               # fix permission for rotate file
	mv /usr/share/X11/xorg.conf.d/{10,45}-evdev.conf             # reorder
	cat << EOF > /lib/firefox/distribution/policies.json
{
	"policies": {
		"DisableAppUpdate": true,
		"DisableFirefoxAccounts": true,
		"DisableFirefoxStudies": true,
		"DisableFormHistory": true,
		"DisablePocket": true,
		"DisableTelemetry": true,
		"DontCheckDefaultBrowser": true,
		"HardwareAcceleration": false,
		"OfferToSaveLogins": false,
		"OverrideFirstRunPage": "",
		"PasswordManagerEnabled": false,
		"SkipOnboarding": true,
		"Preferences": {
			"accessibility.force_disabled": 1,
			"browser.cache.disk.enable": false,
			"browser.newtabpage.activity-stream.feeds.telemetry": false,
			"browser.preferences.defaultPerformanceSettings.enabled": false,
			"browser.sessionhistory.max_total_viewers": 0,
			"browser.sessionstore.interval": 600000,
			"browser.sessionstore.resume_from_crash": false,
			"browser.startup.homepage_override.mstone": "ignore",
			"dom.ipc.processCount": 1,
			"layout.css.devPixelsPerPx": "1.00",
			"layout.css.prefers-color-scheme.content-override": 0
		}
	}
}
EOF
else
	cmdline_txt=${cmdline_txt/tty3*/tty1}
	config_txt=$( sed '/hdmi_force_hotplug/ d' <<< $config_txt )
	rm -f $dir_systemd/{bootsplash,localbrowser}* $dirsystem/localbrowser.conf
fi
# iwd
if [[ -e /bin/iwctl ]]; then
	mkdir -p /var/lib/iwd/ap
	cat << EOF > /var/lib/iwd/ap/rAudio.ap
[Security]
Passphrase=raudioap

[IPv4]
Address=192.168.5.1
EOF
	groupadd netdev # fix: group for iwd
else
	rm -f /etc/iwd/main.conf
fi
# mpd
chsh -s /bin/bash mpd
alsactl store
# samba
if [[ -e /bin/smbd ]]; then
	( echo ros; echo ros ) | smbpasswd -s -a root
else
	rm -rf /etc/samba
fi
# shairport-sync
if [[ ! -e /bin/shairport-sync ]]; then
	rm /etc/shairport-sync.conf $dir_systemd/shairport.service
	rm -rf $dir_systemd/shairport-sync.service.d/
fi
# snapcast
if [[ -e /bin/snapclient ]]; then
	echo 'SNAPCLIENT_OPTS="--latency=800"' > /etc/default/snapclient
	sed -i -E -e '/^source/ s/(name=).*/\1rAudio/
' -e '/^#bind_to_address/ a\
bind_to_address = 0.0.0.0
' /etc/snapserver.conf
fi
# spotifyd
[[ -e /bin/spotifyd ]] && ln -s /lib/systemd/{user,system}/spotifyd.service
# upmpdcli
if [[ -e /bin/upmpdcli ]]; then
	dir=/var/cache/upmpdcli/ohcreds
	file_pem=$dir/credkey.pem
	mkdir -p $dir
	openssl genrsa -out $file_pem 4096
	openssl rsa -in $file_pem -RSAPublicKey_out
	chown upmpdcli:root $file_pem
else
	rm -rf /etc/upmpdcli.conf $dir_systemd/upmpdcli.service
fi
# system
echo ". $dirbash/bashrc" >> /etc/bash.bashrc
echo "00 01 * * * $dirsettings/addons-data.sh" | crontab -
if ! locale | grep -q -m1 ^LANG=C.UTF-8; then
	if ! grep -q ^C.UTF-8 /etc/locale.gen; then
		echo 'C.UTF-8 UTF-8' >> /etc/locale.gen
		locale-gen
	fi
	localectl set-locale LANG=C.UTF-8
fi
curl -sL https://github.com/archlinuxarm/PKGBUILDs/raw/master/core/pacman-mirrorlist/mirrorlist \
	-o /etc/pacman.d/mirrorlist
ln -sf $dirbash/motd.sh /etc/profile.d/ # motd
sed -i '/^-.*pam_systemd_home/ s/^/#/' /etc/pam.d/system-auth # fix freedesktop.home1.service not found
sed -i -E 's/^#*(PermitEmptyPasswords ).*/\1no/' /etc/ssh/sshd_config # login faster
sed -i -E 's/^#*(SystemMaxUse=)/\199M/' /etc/systemd/journald.conf
sed -i 's/#NTP=.*/NTP=pool.ntp.org/' /etc/systemd/timesyncd.conf
systemctl daemon-reload
systemctl disable systemd-homed $disable
systemctl enable avahi-daemon cronie devmon@http nginx php-fpm startup websocket $enable
hostnamectl set-hostname rAudio
timedatectl set-timezone UTC
# users
bar Set root password
chpasswd <<< root:ros
while read user; do
	chage -E -1 $user # set expire to none
done < <( cut -d: -f1 /etc/passwd )
usermod -a -G root http # add user http to group root to allow /dev/gpiomem access
chown -R http:http /etc/fstab /etc/netctl /etc/systemd/network
# cmdline.txt config.txt
for v in cmdline_txt config_txt; do
	echo -n "${!v}" > /boot/${v/_/.}
done
#............................
dialog.splash "\
r A u d i o

Created successfully
\Z4$( date -d@$(( $( date +%s ) - $START )) -u +%M:%S )\Zn
\Z1   Reboot ...\Zn"

reboot
