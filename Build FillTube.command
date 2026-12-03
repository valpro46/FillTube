#!/bin/bash
# Double-click to build FillTube and install it in /Applications.
cd "$(dirname "$0")"
pkill -x FillTube 2>/dev/null; sleep 1
if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Apple's command line tools are missing. Click Install in the window that appears, then run this again."
  xcode-select --install
  exit 1
fi
rm -rf FillTube.app
bash ./build.sh 2>&1 | tee build.log
if [ -x FillTube.app/Contents/MacOS/FillTube ]; then
  rm -rf /Applications/FillTube.app
  cp -R FillTube.app /Applications/FillTube.app && echo "INSTALLED: /Applications/FillTube.app" | tee -a build.log
  touch /Applications/FillTube.app
  open /Applications/FillTube.app
else
  echo "BUILD FAILED" | tee -a build.log
fi
