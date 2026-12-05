#!/bin/sh
# Renders entry.png and a 300 px preview (out/preview300.png) with Windows PowerShell + System.Drawing.
# Run from the repository root:  sh tools/render.sh
mkdir -p out
powershell -NoProfile -ExecutionPolicy Bypass -Command "& ([scriptblock]::Create([IO.File]::ReadAllText('tools\render.ps1',[Text.Encoding]::UTF8))) entry.png out\preview300.png"
