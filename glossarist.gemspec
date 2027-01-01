# frozen_string_literal: true

require_relative "lib/glossarist/version"

all_files_in_git = Dir.chdir(File.expand_path(__dir__)) do
  `git ls-files -z`.split("\x0")
end

Gem::Specification.new do |spec|
  spec.name          = "glossarist"
  spec.version       = Glossarist::VERSION
  spec.authors       = ["Ribose"]
  spec.email         = ["open.source@ribose.com"]

  spec.summary       =
    "Concept models for terminology glossaries conforming ISO 10241-1."
  spec.homepage      = "https://github.com/glossarist/glossarist-ruby"
  spec.license       = "BSD-2-Clause"
  spec.required_ruby_version = Gem::Requirement.new(">= 3.4.0")

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["bug_tracker_uri"] = "#{spec.homepage}/issues"
  spec.metadata["rubygems_mfa_required"] = "true"

  # Specify which files should be added to the gem when it is released.
  spec.files         = all_files_in_git
    .reject { |f| f.match(%r{\A(?:test|spec|features|bin|\.)/}) }

  spec.bindir        = "exe"
  spec.executables   = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  spec.add_dependency "lutaml", "~> 0.12.48"
  spec.add_dependency "paint", "~> 2.3"
  spec.add_dependency "precono", "~> 0.1"
  spec.add_dependency "rdf-turtle", "~> 3.3"
  spec.add_dependency "relaton", "~> 3.1"
  spec.add_dependency "rubyzip", "~> 3.7"
  spec.add_dependency "shacl", "~> 0.4"
  # The STS importer follows the sts 0.6 model (IsoSts::Front has no
  # std_meta); 0.5.x is not supported.
  spec.add_dependency "sts", "~> 0.6"
  spec.add_dependency "table_tennis", "~> 0.0"
  spec.add_dependency "tbx", "~> 0.1"
  spec.add_dependency "thor"
  # Units/quantities ingest (Glossarist::Units::Ingestor) wraps the
  # unitsdb gem (unitsml/unitsdb-ruby) for parsing unitsdb data dirs.
  spec.add_dependency "unitsdb", "~> 2.2"
  # UnitsML: unitsml(...) expression parsing and UnitsML XML / MathML /
  # LaTeX rendering of unit and quantity entities (unitsml/unitsml-ruby).
  spec.add_dependency "unitsml", "~> 0.6"
  # Plurimath is the authoritative mathematical model: Glossarist::Formula
  # reads its notation vocabulary from Plurimath::Math::VALID_TYPES and
  # parses/renders expressions through Plurimath::Math.parse.
  spec.add_dependency "plurimath", "~> 0.12"
  spec.add_dependency "yeptris", "~> 0.6.59"
end
