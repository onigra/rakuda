# frozen_string_literal: true

require_relative "contents"
require_relative "post_loader"
require_relative "page_loader"

module Rakuda
  module Content
    class ContentsLoader
      def self.load(source_dir, config)
        Contents.new(
          posts: PostLoader.load(source_dir, config),
          pages: PageLoader.load(source_dir, config)
        )
      end
    end
  end
end
