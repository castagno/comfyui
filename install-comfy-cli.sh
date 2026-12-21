#!/bin/bash

sudo apt update && sudo apt install -y python3 python3-venv pipx git

pipx ensurepath

pipx install comfy-cli

exit 0
