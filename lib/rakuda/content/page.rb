# frozen_string_literal: true

module Rakuda
  module Content
    Page = Data.define(:title, :url, :body, :date, :summary, :has_more, :content)
  end
end
