#!/usr/bin/env bash
# Arch + GNOME в стиле Ubuntu. ТОЛЬКО для виртуальной машины.
set -euo pipefail

die() { echo "ОШИБКА: $*"; exit 1; }
[ -d /run/archiso ] || die "запускайте из установочного ISO Arch"
systemd-detect-virt -q || die "это не виртуалка, ничего не делаю"
ping -c 2 archlinux.org >/dev/null 2>&1 || die "нет интернета"

umount -R /mnt 2>/dev/null || true
swapoff -a

lsblk -d -e 7,11 -o NAME,SIZE,MODEL
read -rp "Имя виртуального диска (например sda): " D
DISK="/dev/$D"
[ -b "$DISK" ] && [ "$(lsblk -dno TYPE "$DISK")" = disk ] || die "нет такого диска"
[ "$(lsblk -bdno SIZE "$DISK")" -ge 20000000000 ] || die "нужен диск от 20 ГБ"
read -rp "ВСЁ на $DISK будет стёрто. Напишите yes: " ok
[ "$ok" = yes ] || exit 0

read -rp "Имя пользователя (маленькие латинские буквы): " U
[[ "$U" =~ ^[a-z][a-z0-9_-]*$ && "$U" != root ]] || die "плохое имя"
read -rsp "Пароль (при вводе не виден): " P; echo
read -rsp "Ещё раз: " P2; echo
[ -n "$P" ] && [ "$P" = "$P2" ] || die "пароли не совпали"

timedatectl set-ntp true
wipefs -af "$DISK"
if [ -d /sys/firmware/efi ]; then
  printf 'label: gpt\nsize=512M, type=U\ntype=L\n' | sfdisk "$DISK"
else
  printf 'label: gpt\nsize=1M, type=21686148-6449-6E6F-744E-656564454649\ntype=L\n' | sfdisk "$DISK"
fi
udevadm settle
S=""; [[ "$D" =~ [0-9]$ ]] && S=p
mkfs.ext4 -F "${DISK}${S}2"
mount "${DISK}${S}2" /mnt
if [ -d /sys/firmware/efi ]; then
  mkfs.fat -F32 "${DISK}${S}1"
  mount --mkdir "${DISK}${S}1" /mnt/boot/efi
fi

pacman -Sy --noconfirm archlinux-keyring
pacstrap -K /mnt base linux grub efibootmgr sudo nano networkmanager \
  gnome gdm firefox ttf-ubuntu-font-family noto-fonts-emoji flatpak \
  base-devel git sassc glib2-devel
genfstab -U /mnt >> /mnt/etc/fstab

ln -sf /usr/share/zoneinfo/Europe/Warsaw /mnt/etc/localtime
sed -i 's/^#\(en_US.UTF-8\|ru_RU.UTF-8\)/\1/' /mnt/etc/locale.gen
arch-chroot /mnt locale-gen
echo "LANG=ru_RU.UTF-8" > /mnt/etc/locale.conf
echo "arch-vm" > /mnt/etc/hostname

arch-chroot /mnt useradd -m -G wheel "$U"
printf '%s:%s\nroot:%s\n' "$U" "$P" "$P" | arch-chroot /mnt chpasswd
echo '%wheel ALL=(ALL:ALL) ALL' > /mnt/etc/sudoers.d/wheel
chmod 440 /mnt/etc/sudoers.d/wheel
arch-chroot /mnt systemctl enable gdm NetworkManager

case "$(systemd-detect-virt)" in
  oracle) arch-chroot /mnt pacman -S --noconfirm virtualbox-guest-utils
          arch-chroot /mnt systemctl enable vboxservice ;;
  vmware) arch-chroot /mnt pacman -S --noconfirm open-vm-tools gtkmm3
          arch-chroot /mnt systemctl enable vmtoolsd ;;
  kvm|qemu) arch-chroot /mnt pacman -S --noconfirm spice-vdagent qemu-guest-agent ;;
esac

# Док слева, как в Ubuntu (пакет из AUR)
arch-chroot /mnt runuser -l "$U" -c \
  'git clone https://aur.archlinux.org/gnome-shell-extension-dash-to-dock.git dtd && cd dtd && makepkg --noconfirm' \
  && arch-chroot /mnt bash -c "pacman -U --noconfirm /home/$U/dtd/*.pkg.tar.zst" \
  || echo "Док не установился, остальное будет работать."
rm -rf "/mnt/home/$U/dtd"

mkdir -p /mnt/etc/dconf/profile /mnt/etc/dconf/db/local.d
printf 'user-db:user\nsystem-db:local\n' > /mnt/etc/dconf/profile/user
cat > /mnt/etc/dconf/db/local.d/00-ubuntu <<'CONF'
[org/gnome/shell]
enabled-extensions=['dash-to-dock@micxgx.gmail.com']
favorite-apps=['firefox.desktop','org.gnome.Nautilus.desktop','org.gnome.Software.desktop','org.gnome.Console.desktop']

[org/gnome/shell/extensions/dash-to-dock]
dock-position='LEFT'
dock-fixed=true
extend-height=true
disable-overview-on-startup=true

[org/gnome/desktop/interface]
color-scheme='prefer-dark'
accent-color='orange'
font-name='Ubuntu 11'

[org/gnome/desktop/wm/preferences]
button-layout=':minimize,maximize,close'

[org/gnome/desktop/input-sources]
sources=[('xkb','us'),('xkb','ru')]
CONF
arch-chroot /mnt dconf update

if [ -d /sys/firmware/efi ]; then
  arch-chroot /mnt grub-install --target=x86_64-efi --efi-directory=/boot/efi --removable
else
  arch-chroot /mnt grub-install --target=i386-pc "$DISK"
fi
arch-chroot /mnt grub-mkconfig -o /boot/grub/grub.cfg

umount -R /mnt
echo "ГОТОВО. Напишите poweroff, извлеките ISO и включите виртуалку."
