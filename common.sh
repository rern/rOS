#!/bin/bash

#. <( curl -sL https://github.com/rern/rOS/raw/main/common.sh )

BRANCH="${BRANCH:-main}"

banner() { # should be used on start stdout to screen
	local cols
	clear -x
	cols=$( tput cols )
	printf "\n\e[44m%*s" $cols
	printf "\n%-${cols}s" "  $( echo -e "$@" )"
	printf "\n%*s\e[0m\n\n" $cols
}
bar() {
	echo -e "\n\e[44m  \e[0m $@\n"
}
BR.mount() { # create.sh, image-create.sh
	mkdir -p BOOT ROOT
	mount -o rw,noatime,nodiratime $PART_B BOOT
	mount -o rw,noatime,nodiratime $PART_R ROOT
}
BR.unmount() {
	if findmnt BOOT &> /dev/null; then
		rm -f BOOT/{features,release}
		umount -l BOOT ROOT &> /dev/null
		rmdir BOOT ROOT &> /dev/null
	fi
}
commandExists() {
	command -v $1 &> /dev/null && return 0
}
countsReset() { # countRadio - count and update $dirmpd/radio
	local f i list
	for f in /srv/http/data/webradio/*/data; do
		(( i++ ))
		list+="
$( head -n 1 "$f" )^^$( dirname "$f" )"
	done
	cat << EOF > $dirmpd/counts
{
  "song"      : 0
, "playlists" : 0
, "webradio"  : $i
}
EOF
	awk NF <<< $list > /srv/http/data/mpd/radio
}
dialog.error_exit() {
	dialog $opt_msg "
$warn Error:

$( echo -e "$@" )
" 0 0
	clear -x
	exit 1
#-------------------------------------------------------------------------------
}
dialog.info() {
	dialog $opt_info "
$@
" 9 $W

}
dialog.ip() {
	local ip ip_oct4
	ip_base=${ip_base:-$( ipBase )}
	[[ $2 ]] && ip_input=$2 || ip_input=$ip_base
	ip=$( dialog.input "\Z1$1:\Zn" $ip_input )
	[[ ${ip%.*}. == $ip_base ]] && ip_oct4=${ip/$ip_base}
	if [[ $ip_oct4 && $ip_oct4 == [0-9]* ]] && (( $ip_oct4 > 0 && $ip_oct4 < 255 )); then
		echo $ip
	else
		dialog $opt_msg "
Invalid IP: \Z1$ip\Zn

" 0 0 && dialog.ip "$1"
	fi
}
dialog.input() {
	dialog $opt_input "
 $1

" 8 40 "$2"
}
dialog.menu() { # dialog --menu $1=title $2=multiline list
	local -a list
	readarray -t list < <( awk 'NF {print ++i; print}' <<< $2 )
#............................
	dialog $opt_menu "
$1:
" 8 0 0 "${list[@]}"
}
dialog.retry() {
	dialog $opt_msg "
$warn $( echo -e "$@" )

Retry?
" 0 0
}
dialog.sd() {
	local dev dev_gib l p s
	udisk2Toggle off
#............................ (no --sleep 1)
	dialog $option --infobox "
$logo

Insert $sd_usb


\Z4If already inserted, remove and reinsert.\Zn
" 9 $W
	s=15
	while read l; do
		dev_gib=$( grep -m1 -E '^(sd|mmcblk).* GiB' <<< $l )
		[[ $dev_gib ]] && break
	done < <( timeout $s dmesg -tW )
	if [[ ! $dev_gib ]]; then
		dialog.retry "No devices inserted in ${s}s." && dialog.sd
		return
#..............................................................................
	fi
	if [[ $dev_gib == sd* ]]; then
		dev=/dev/$( awk -F'[][]' '{print $2}' <<< $dev_gib ) # sd 5:0:0:0: [sdX] ... (31.9 GB/29.7 GiB)
	else
		dev=/dev/${dev_gib/:*}                               # mmcblkN: mmcN:0001 SD32G 29.7 GiB
		p=p
	fi
	echo $dev $dev${p}1 $dev${p}2
	udisk2Toggle on
}
dialog.splash() {
	local h l line lines txt w
	lines="
$logo

$@"
	while read -r line; do # -r keep backslash
		l=$( sed 's/\\Z.//g' <<< $line ) # remove text color \Zn
		w=$(( ( W - ${#l} ) / 2 - 2 )) # -2: l/r border
		txt+="
$( printf '%*s' $w )$line"
	done <<< $lines
	h=$(( $( wc -l <<< $txt ) + 3 ))
	(( $( wc -l <<< $@ ) == 1 )) && (( h++ ))
	tput civis # fix: hide cursor at corner
	dialog $opt_info "$txt" $h $W;  tput cnorm # restore cursor
}
githubRepoLatest() {
	curl -sL -o /dev/null -w %{url_effective} $1/releases/latest | awk -F/ '{print $NF}'
}
ipBase() {
	ip route get 1.1.1.1 | grep -oP '(?<=src ).*\..*\..*\.'
}
kbKey() {
	echo "\Zr\Zb $1 \Zn"
}
liveUSB() {
	[[ $( stat -f -c %T $PWD ) =~ ^(overlayfs|ramfs|tmpfs)$ ]] && return 0
}
package.nala_install() {
	nala fetch -y --auto
	nala $@
}
package.rate_mirrors() {
	local arch https_ratemirrors latest target
	if ! commandExists rate_mirrors; then
		https_ratemirrors=https://github.com/westandskif/rate-mirrors
		latest=$( githubRepoLatest $https_ratemirrors )
		curl -sL $https_ratemirrors/releases/download/$latest/rate-mirrors-$latest-$( uname -m )-unknown-linux-musl.tar.gz \
			| bsdtar xf - --strip-components=1 -C /usr/bin */rate_mirrors
	fi
	[[ $1 ]] && arch=$1 || arch=$( sed -n '/^ID=/ {s/^ID=//; p}' /etc/os-release )
	[[ $2 ]] && target=$2 || target=/etc/pacman.d/mirrorlist
	rate_mirrors --allow-root --disable-comments-in-file --save=$target $arch
}
package.required() {
	package.toInstall $@ || return
#..............................................................................
	for cmd_pm in apk apt brew dnf pacman yum zypper; do
		commandExists $cmd_pm && break
	done
	if [[ $pkgs == *bsdtar* ]]; then
		case $cmd_pm in
			dnf | yum ) pkg_bsdtar=bsdtar;;
			apt )       pkg_bsdtar=libarchive-tools;;
			* )         pkg_bsdtar=libarchive;;
		esac
		pkgs=${pkgs/bsdtar/$pkg_bsdtar}
	fi
	[[ $pkgs == *sfdisk* ]] && pkgs=${pkgs/sfdisk/fdisk} # puppy linux
	if [[ $pkgs == *ssh* ]]; then                        # antiX
		case $cmd_pm in
			apt )       pkgs=${pkgs/ssh/openssh-client};;
			dnf | yum ) pkgs=${pkgs/ssh/openssh-clients};;
			* )         pkgs=${pkgs/ssh/openssh};;
		esac
	fi
	[[ $pkgs == *nmap* && $cmd_pm == pacman ]] && pkgs+=' gcc-libs' # manjaro: libgcc conflicts
	install_pkgs="install -y $pkgs"
	bar Install packages: $pkgs
	case $cmd_pm in
		apk )
			apk update
			apk add $pkgs
			;;
		apt )
			if commandExists nala; then # rank pkage servers + install
				package.nala_install $install_pkgs
			else
				apt update
				if liveUSB; then
					apt install -y nala
					package.nala_install $install_pkgs
				else
					apt $install_pkgs
				fi
			fi
			;;
		brew )
			brew update
			brew ${install_pkgs/ -y}
			;;
		dnf )
			dnf $install_pkgs
			;;
		pacman )
			liveUSB && package.rate_mirrors
			pacman -Syy --noconfirm $pkgs
			;;
		yum )
			yum $install_pkgs
			;;
		zypper )
			zypper refresh
			zypper $install_pkgs
			;;
	esac
	package.toInstall $@ && package.required $pkgs
}
package.toInstall() {
	pkgs=
	for p in $@; do
		! commandExists $p && pkgs+=" $p "
	done
	[[ $pkgs ]] && return 0
}
trapExit() {
	kill -TERM -$$ &> /dev/null
	BR.unmount
	exit
}
udisk2Toggle() {
	! pidof systemd &> /dev/null && return
#..............................................................................
	if [[ $1 == off ]] && systemctl -q is-active udisks2; then
		systemctl stop udisks2
		systemctl mask --runtime udisks2 &> /dev/null
	elif [[ $1 == on ]] && ! systemctl -q is-active udisks2; then
		systemctl unmask --runtime udisks2 &> /dev/null
		systemctl start udisks2
	fi
}
https_rern=https://github.com/rern
https_raudio=$https_rern/rAudio
https_ros=$https_rern/rOS/raw/$BRANCH
https_io=$https_rern/rern.github.io/raw/$BRANCH
opt_ssh='-qtt -o ConnectTimeout=3
			  -o StrictHostKeyChecking=no
			  -o UserKnownHostsFile=/dev/null'

logo='\Zr\Z4+R\Zn'
warn='\Zr\Z1 ! \Zn'
sd_usb='\Z1SD card\Zn / \Z4USB drive\Zn'
W=50
# auto fit: 0 0
#    0 0   - h w
#    8 0 0 - hf h w - checklist / menu (hf=8 - frame + button)
                 # keep spaces/tabs
option='--colors --no-collapse --no-shadow --stdout'
[[ $BRANCH != main ]] && option+=" --title $BRANCH"
opt_gauge="$option --gauge"                                  # no buttons
 opt_info="$option --sleep 2 --infobox"                      # no buttons
  opt_msg="$option --msgbox"                                 # <OK> only
opt_yesno="$option --yesno"                                  # <Yes> <No>
# --nocancel         (center <OK>, [ctrl+c]=cancel)
option+=' --nocancel'
opt_input="$option --inputbox"
 opt_menu="$option --menu"                                   # select single
                   # no number  multiline stdout
opt_check="$option --no-items --separate-output --checklist" # select multiple
