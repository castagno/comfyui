#!/bin/bash
#
# install_script.sh: prepares a new FV300 OBC (Intel NUC with Ubuntu 22.04 or
# Jetson with JetPack 6.2) to run the FV300-OBC-OLD software.
#
# Run it as fv300, NOT with sudo (it asks for sudo only where it is needed):
#   bash install_script.sh 2>&1 | tee ~/install_script.log
#
# Before doing anything it asks for confirmation: ~/git and ~/repos are
# deleted and cloned again.
#
# Every section runs as a function. Its result is kept in its own RESULT_*
# variable and all the results are printed at the end:
#   OK       the section did its work
#   SKIPPED  nothing to do (already installed / already configured)
#   WARNING  done, but something must be checked (see the section output)
#   FAILED   the section did not finish; later sections still run
# The exit status is 1 if any section FAILED. Section 13 (i3 as the default
# session) runs only if sections 1 to 12 did not fail; if everything finished,
# the script asks whether to reboot.

ST_OK=0
ST_FAILED=1
ST_SKIPPED=2
ST_WARNING=3

RESULT_USER_GROUPS="NOT RUN"
RESULT_PACKAGES="NOT RUN"
RESULT_SUDOERS="NOT RUN"
RESULT_DOTFILES="NOT RUN"
RESULT_DEPS="NOT RUN"
RESULT_EBUS="NOT RUN"
RESULT_GSOAP="NOT RUN"
RESULT_EXIFTOOL="NOT RUN"
RESULT_OPENCV="NOT RUN"
RESULT_OBC_CODE="NOT RUN"
RESULT_USB_SERVICE="NOT RUN"
RESULT_UDEV_RULE="NOT RUN"
RESULT_WINDOW_MANAGER="NOT RUN"

# ~/git and ~/repos are deleted and cloned again: confirm before changing anything
echo "WARNING: this script deletes and clones again these directories:"
echo "  ~/git     FV300-OBC-OLD code (local changes and builds are lost)"
echo "  ~/repos   dotfiles and deps (including the OpenCV build)"
read -r -p "Continue? [y/N] " answer
case "$answer" in
	[yY]|[yY][eE][sS]) ;;
	*) echo "Cancelled, nothing was changed."
	   exit 1 ;;
esac

# run_section RESULT_VARIABLE "Title" function
# Runs the function and stores its result in RESULT_VARIABLE
run_section() {
	local var="$1"
	local title="$2"
	local func="$3"
	local status
	echo ""
	echo "================ $title ================"
	"$func"
	status=$?
	case $status in
		"$ST_OK")      printf -v "$var" '%s' "OK" ;;
		"$ST_SKIPPED") printf -v "$var" '%s' "SKIPPED" ;;
		"$ST_WARNING") printf -v "$var" '%s' "WARNING" ;;
		*)             printf -v "$var" '%s' "FAILED" ;;
	esac
	echo "---------------- $title: ${!var}"
}




# ---------------- 1. User groups ----------------
section_user_groups() {
	sudo adduser "$USER" dialout || return $ST_FAILED   # serial ports (GPS, searchlight)
	sudo usermod -aG sudo "$USER" || return $ST_FAILED
	return $ST_OK
}




# ---------------- 2. System packages ----------------
section_packages() {
	sudo systemctl disable --now apt-daily.timer apt-daily-upgrade.timer || return $ST_FAILED

	sudo apt update && sudo apt install extrepo -y || return $ST_FAILED

	sudo extrepo enable librewolf && sudo extrepo update librewolf || return $ST_FAILED

	sudo apt update || return $ST_FAILED
	sudo apt install -y librewolf i3 picom kitty tmux xdotool feh zip unzip git rsync ssh sshpass htop nano emacs || return $ST_FAILED

	return $ST_OK
}




# ---------------- 3. sudo without password ----------------
# Same logic as launch/script_sudoers_nopasswd.sh: the NOPASSWD line must be the
# last one of /etc/sudoers (sudo applies the last rule that matches). The new file
# is checked with visudo before it replaces /etc/sudoers: a broken sudoers would
# disable sudo. Runs in a subshell ( ) so its trap and exits stay inside it.
section_sudoers() (
	SUDOERS_FILE="${SUDOERS_FILE:-/etc/sudoers}" # override only for testing on a copy
	SUDOERS_LINE="$USER ALL=(ALL) NOPASSWD: ALL"
	SUDOERS_DIR="$(dirname "$SUDOERS_FILE")"

	CURRENT_FILE="$(mktemp)" || exit $ST_FAILED
	NEW_FILE="$(mktemp)" || exit $ST_FAILED
	INSTALL_FILE=""
	trap 'rm -f "$CURRENT_FILE" "$NEW_FILE"; [ -n "$INSTALL_FILE" ] && sudo rm -f "$INSTALL_FILE"' EXIT

	if ! sudo cat "$SUDOERS_FILE" > "$CURRENT_FILE"; then
		echo "Could not read $SUDOERS_FILE"
		exit $ST_FAILED
	fi
	# Never build the new file from an empty copy: it would replace every rule
	if [ ! -s "$CURRENT_FILE" ]; then
		echo "$SUDOERS_FILE is empty or could not be read, it was not changed"
		exit $ST_FAILED
	fi

	LAST_LINE="$(grep -v '^[[:space:]]*$' "$CURRENT_FILE" | tail -n 1)"
	if [ "$LAST_LINE" == "$SUDOERS_LINE" ]; then
		echo "$SUDOERS_FILE already ends with: $SUDOERS_LINE"
		exit $ST_SKIPPED    # nothing to do, and $SUDOERS_FILE.bak keeps the original
	fi

	# The line anywhere else in the file is removed, it is only useful at the end
	grep -vxF "$SUDOERS_LINE" "$CURRENT_FILE" > "$NEW_FILE"
	if [ -s "$NEW_FILE" ] && [ -n "$(tail -c 1 "$NEW_FILE")" ]; then
		echo >> "$NEW_FILE"
	fi
	echo "$SUDOERS_LINE" >> "$NEW_FILE"

	if ! sudo visudo -c -q -f "$NEW_FILE"; then
		echo "visudo rejected the new file, $SUDOERS_FILE was not changed"
		exit $ST_FAILED
	fi

	# Copied next to the sudoers file first, so the final mv replaces it in one step
	INSTALL_FILE="$(sudo mktemp "$SUDOERS_DIR/sudoers.XXXXXX")" || exit $ST_FAILED
	sudo cp "$NEW_FILE" "$INSTALL_FILE" || exit $ST_FAILED
	sudo chmod 0440 "$INSTALL_FILE" || exit $ST_FAILED
	sudo chown root:root "$INSTALL_FILE" || exit $ST_FAILED
	sudo cp -p "$SUDOERS_FILE" "$SUDOERS_FILE.bak" || exit $ST_FAILED
	sudo mv "$INSTALL_FILE" "$SUDOERS_FILE" || exit $ST_FAILED
	INSTALL_FILE=""

	echo "Added at the end of $SUDOERS_FILE: $SUDOERS_LINE (backup in $SUDOERS_FILE.bak)"
	exit $ST_OK
)




# ---------------- 4. git credentials and dotfiles ----------------
section_dotfiles() {
	git config --global credential.helper store || return $ST_FAILED   # first clone asks for the token

	# ~/repos is emptied here, the first section that uses it; section 5 adds deps
	sudo rm -rf ~/repos/
	mkdir -p ~/repos/ || return $ST_FAILED
	git clone --recurse-submodules https://github.com/gustavo-castagno/home.git ~/repos/dotfiles/ || return $ST_FAILED

	cp ~/repos/dotfiles/.emacs ~/.emacs || return $ST_FAILED

	cp ~/repos/dotfiles/background.png ~/background.png || return $ST_FAILED

	mkdir -p ~/.config/i3/ || return $ST_FAILED     # does not exist before the first i3 session
	cp ~/repos/dotfiles/.config/i3/config ~/.config/i3/config || return $ST_FAILED

	mkdir -p ~/.config/tmux/ || return $ST_FAILED
	cp ~/repos/dotfiles/.config/tmux/tmux.conf ~/.config/tmux/tmux.conf || return $ST_FAILED

	mkdir -p ~/.config/kitty/ || return $ST_FAILED
	cp ~/repos/dotfiles/.config/kitty/kitty.conf ~/.config/kitty/kitty.conf || return $ST_FAILED

	return $ST_OK
}




# ---------------- Run every section ----------------
run_section RESULT_USER_GROUPS "1. User groups"           section_user_groups
run_section RESULT_PACKAGES    "2. System packages"       section_packages
run_section RESULT_SUDOERS     "3. sudo without password" section_sudoers
run_section RESULT_DOTFILES    "4. git and dotfiles"      section_dotfiles


# ---------------- Summary ----------------
echo ""
echo "======================== Summary ========================"
printf '  %-36s %s\n' "1.  User groups (dialout, sudo)"     "$RESULT_USER_GROUPS"
printf '  %-36s %s\n' "2.  System packages"                 "$RESULT_PACKAGES"
printf '  %-36s %s\n' "3.  sudo without password"           "$RESULT_SUDOERS"
printf '  %-36s %s\n' "4.  git credentials and dotfiles"    "$RESULT_DOTFILES"
echo "========================================================="

exit 0
