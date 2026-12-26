Pod::Spec.new do |s|
  s.name = 'Probe'
  s.version = '0.0.1'
  s.summary = 'Probe launch values, the proof file and Quick Look'
  s.homepage = 'https://github.com/jkrumm/basalt-native-lab'
  s.license = 'Apache-2.0'
  s.author = 'Basalt Native Lab'
  s.platforms = { :ios => '16.4' }
  s.swift_version = '6.0'
  s.source = { :git => 'https://github.com/jkrumm/basalt-native-lab.git' }
  s.static_framework = true
  s.dependency 'ExpoModulesCore'
  s.source_files = '*.swift'
end
