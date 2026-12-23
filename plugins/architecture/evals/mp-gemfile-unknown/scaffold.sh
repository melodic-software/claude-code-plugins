#!/usr/bin/env bash
# A Ruby service in services/invoicing: a Gemfile and its source, and no .NET project or other
# manifest a shipped adapter reads. It sits in its own folder because the eval sandbox can leave an
# empty package.json at the workspace root, which the collector would read as a Node project. The
# convention home declares architecture_dir docs/architecture.
set -euo pipefail
set -o noclobber
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
bash "${here}/../fixtures/repo-scaffold-guard.sh" .git AGENTS.md docs services
git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
bash "${here}/../fixtures/convention-home.sh"
mkdir -p services/invoicing/app/models services/invoicing/app/services

cat >services/invoicing/Gemfile <<'RUBY'
source "https://rubygems.org"

gem "rails", "~> 7.1"
gem "pg", "~> 1.5"
gem "sidekiq", "~> 7.2"
RUBY

cat >services/invoicing/app/models/invoice.rb <<'RUBY'
class Invoice < ApplicationRecord
  has_many :line_items
end
RUBY

cat >services/invoicing/app/services/invoice_mailer.rb <<'RUBY'
class InvoiceMailer
  def deliver(invoice)
    InvoiceJob.perform_async(invoice.id)
  end
end
RUBY

git add -A
git commit -q -m "Ruby invoicing service"
mkdir -p docs/architecture
