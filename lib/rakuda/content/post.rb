# frozen_string_literal: true

module Rakuda
  module Content
    Post = Data.define(:title, :slug, :date, :draft, :body, :url, :summary, :has_more)
  end
end
