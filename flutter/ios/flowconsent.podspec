Pod::Spec.new do |s|
  s.name             = 'flowconsent'
  s.version          = '0.1.0'
  s.summary          = 'FlowConsent for Flutter.'
  s.homepage         = 'https://flowconsent.com'
  s.license          = { :type => 'MIT', :file => '../LICENSE' }
  s.author           = 'BeBranded'
  s.source           = { :path => '.' }
  s.source_files     = 'flowconsent/Sources/flowconsent/**/*.swift'
  s.dependency 'Flutter'
  s.platform         = :ios, '14.0'
  s.swift_version    = '5.9'
end
