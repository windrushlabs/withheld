require_relative "lib/withheld/version"

Gem::Specification.new do |spec|
  spec.name        = "withheld"
  spec.version     = Withheld::VERSION
  spec.authors     = [ "Windrush Labs" ]
  spec.email       = [ "support@windrushlabs.com" ]
  spec.homepage    = "https://github.com/windrushlabs/withheld"
  spec.summary     = "Rails engine for redacting PDFs with burned-in redactions."
  spec.description = "Withheld is a mountable Rails engine for redacting PDFs. An agent or a person marks what to remove, a person reviews it, and Withheld rebuilds the document from page images with the redactions painted into the pixels."
  spec.license     = "MIT"
  spec.required_ruby_version = ">= 3.3.0"

  spec.metadata["source_code_uri"] = "https://github.com/windrushlabs/withheld"
  spec.metadata["changelog_uri"] = "https://github.com/windrushlabs/withheld/blob/main/CHANGELOG.md"
  spec.metadata["bug_tracker_uri"] = "https://github.com/windrushlabs/withheld/issues"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    Dir["{app,config,db,lib,vendor}/**/*", "CHANGELOG.md", "MIT-LICENSE", "README.md", "SECURITY.md"]
  end

  spec.add_dependency "nokogiri", "~> 1.18"
  spec.add_dependency "prawn", "~> 2.5"
  spec.add_dependency "rails", "~> 8.1"
end
