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
  s.source_files = '*.swift'
  # Copied here by arms/expo/build.sh: the seed manifest and the reader corpus the core reads.
  s.resources = ['resources/manifest.json', 'resources/reader']
end
