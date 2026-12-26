#!/usr/bin/env bash
# Запускать из live-флешки Arch Linux: bash arch.sh
set -e

if [ ! -d /run/archiso ]; then
  echo "Запустите этот скрипт из установочной флешки Arch."
  exit 1
fi

if ! ping -c 2 archlinux.org >/dev/null 2>&1; then
  echo "Нет интернета. Подключите кабель или Wi-Fi через iwctl и запустите снова."
  exit 1
fi

timedatectl set-ntp true

echo "Ваши диски:"
lsblk -d -o NAME,SIZE,MODEL
echo
echo "ВНИМАНИЕ: разметка всего диска сотрёт Windows и все файлы на нём."
read -rp "Файлы сохранены? Напишите yes: " ok
[ "$ok" = "yes" ] || exit 0

pacman -Sy --noconfirm archlinux-keyring archinstall
archinstall
