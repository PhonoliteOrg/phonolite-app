Pod::Spec.new do |s|
  s.name = 'phonolite_vibe'
  s.version = '0.1.0'
  s.summary = 'VIBE shuffle picker FFI bindings for Phonolite.'
  s.description = 'Rust VIBE picker used by the Phonolite Flutter app to shuffle downloaded songs.'
  s.homepage = 'https://example.invalid'
  s.license = { :type => 'MIT' }
  s.author = { 'Phonolite' => 'dev@phonolite' }
  s.source = { :path => '.' }
  s.platform = :ios, '12.0'

  s.source_files = 'Classes/**/*.{m,h}'
  s.vendored_libraries = 'libphonolite_vibe.a'

  s.script_phase = {
    :name => 'Build phonolite_vibe',
    :script => 'bash "${PODS_TARGET_SRCROOT}/build_vibe_static.sh"',
    :execution_position => :before_compile,
    :output_files => ['${PODS_TARGET_SRCROOT}/libphonolite_vibe.a']
  }
end
