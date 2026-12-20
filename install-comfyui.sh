#!/bin/bash

cd ~/

sudo apt update || exit 1

sudo apt install -y git python3 python3-venv python3-pip wget libgl1 libglib2.0-0 || exit 1

echo ""
echo "############################"
echo "#                          #"
echo "#  Dependencies INSTALLED  #"
echo "#                          #"
echo "############################"
echo ""

git clone https://github.com/Comfy-Org/ComfyUI.git || exit 1

echo ""
echo "####################"
echo "#                  #"
echo "#  ComfyUI CLONED  #"
echo "#                  #"
echo "####################"
echo ""

cd ~/ComfyUI
python3 -m venv .venv
source .venv/bin/activate
pip install torch torchvision torchaudio --extra-index-url https://download.pytorch.org/whl/cu130
pip install --upgrade pip
pip install -r requirements.txt

echo ""
echo "############################"
echo "#                          #"
echo "#  Requirements INSTALLED  #"
echo "#                          #"
echo "############################"
echo ""

exit 0
