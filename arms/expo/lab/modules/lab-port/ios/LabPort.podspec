Pod::Spec.new do |s|
  s.name = 'LabPort'
  s.version = '0.1.0'
  s.summary = 'The port of Basalt Lab: launch arguments, signposts, footprint and dataset paths'
  s.homepage = 'https://github.com/jkrumm/basalt-native-lab'
  s.license = 'Apache-2.0'
  s.author = 'Basalt Native Lab'
  s.platforms = { :ios => '16.4' }
  s.swift_version = '6.0'
  s.source = { :git => 'https://github.com/jkrumm/basalt-native-lab.git' }
  s.static_framework = true
  s.dependency 'ExpoModulesCore'
  s.dependency 'SDWebImage'
  # The core's Rust library: Thumbs.swift calls it through the bindings in core/, the same symbols the C++ ones use.
  s.dependency 'LabCore'
  s.source_files = '*.swift', 'core/*.swift'
  s.preserve_paths = 'core/headers/*'
  s.pod_target_xcconfig = { 'SWIFT_INCLUDE_PATHS' => '"$(PODS_TARGET_SRCROOT)/core/headers"' }
  # The app imports this module, so it has to find the C module behind the bindings as well.
  s.user_target_xcconfig = { 'SWIFT_INCLUDE_PATHS' => '"$(PODS_ROOT)/../../modules/lab-port/ios/core/headers"' }
  # Copied here by arms/expo/build.sh: the seed manifest and the reader corpus the core reads.
  s.resources = ['resources/manifest.json', 'resources/reader']
end
