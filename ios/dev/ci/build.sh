#!/bin/zsh
# The app compiled by Xcode against the iPhone's own SDK, both ways at once: Debug for the simulator, and Release for a phone, unsigned.
#   ios/dev/ci/build.sh OUT
# OUT/sim and OUT/phone are what Xcode makes, the first with the program that uses the app as a person does (ios/Walk/). OUT/result/xcode is all that it says,
# and OUT/result/errors.txt the errors and warnings in it (errors.mjs).
# It ends with 1 when either has failed.
set -u
here=${0:A:h}; ios=$here:h:h; out=$1
mkdir -p $out/result/xcode
SECONDS=0
xcodebuild -version | head -1 > $out/xcode

# All errors and not only the first ones: an extension that fails doesn't stop the others, and each target is compiled as a whole, as in ios/check.sh
compile() { # ACTION PROJECT FOLDER CONFIGURATION PLATFORM [SETTING…]
  xcodebuild $1 -project $2 -scheme Ensemble -configuration $4 -destination "generic/platform=$5" -derivedDataPath $3 \
    -IDEBuildingContinueBuildingAfterErrors=YES SWIFT_COMPILATION_MODE=wholemodule \
    COMPILER_INDEX_STORE_ENABLE=NO DEBUG_INFORMATION_FORMAT=dwarf ${@:6}
}
# Xcode begins with the app only when its extensions' code is through (createStartCompilingTask in github.com/swiftlang/swift-build), so one error in an
# extension hides all of the app's. Then the app is compiled by itself too, from a copy of the project in which it has no extensions
alone=$ios/EnsembleAlone.xcodeproj
trap 'rm -rf "${alone:?}"' EXIT
mkdir -p $alone
grep -vE '/\* (PBXTargetDependency|.+\.appex in Embed Foundation Extensions) \*/,$' $ios/Ensemble.xcodeproj/project.pbxproj > $alone/project.pbxproj
make() { # ACTION FOLDER CONFIGURATION PLATFORM [SETTING…]
  local log=$out/result/xcode/$2.txt
  compile $1 $ios/Ensemble.xcodeproj $out/$2 ${@:3} > $log 2>&1
  local ended=$?
  (( ended )) && ! grep -qE "^Swift.*\(in target 'Ensemble' from" $log && compile build $alone $out/$2-alone ${@:3} >> $log 2>&1
  echo $ended > $out/$2.ended
}
make build-for-testing sim Debug 'iOS Simulator' &
make build phone Release iOS CODE_SIGNING_ALLOWED=NO &
wait

# What people get has nothing of the sample in it. That the Debug build has its name shows that the search finds it.
says() { grep -rqF ensemble-sample- $out/$1/Build/Products/*/Ensemble.app }
if [[ $(<$out/sim.ended) == 0 && $(<$out/phone.ended) == 0 ]]; then
  if says phone; then
    echo "error: the sample's content is in the Release build (Core/Sample.swift, App/Sampled.swift)" >> $out/result/xcode/phone.txt
    echo 1 > $out/phone.ended
  elif ! says sim; then
    echo "error: ios/dev/ci/build.sh doesn't find the sample in the Debug build, so it can't tell whether the Release build is without it" >> $out/result/xcode/sim.txt
    echo 1 > $out/sim.ended
  fi
fi

node $here/errors.mjs $out
echo "Compiling $SECONDS" > $out/times
[[ $(<$out/sim.ended) == 0 && $(<$out/phone.ended) == 0 ]]
