source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}" }

gemspec

gem "metanorma-iso", github: "metanorma/metanorma-iso", branch: "main"
gem "kaleidl", "~> 0.1"

group :development, :test do
  gem "rubocop-rake"
  gem "rubocop-rspec"
end
