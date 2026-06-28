# File copy utilities — Crystal port of worktrunk/src/copy.rs
#
# remove_if_exists: removes a file, ignoring NotFound errors.

module WorkTrees
  module Copy
    extend self

    # Remove a file, silently ignoring NotFound errors.
    # Returns nil on success, Exception on non-NotFound error.
    def remove_if_exists(path : String) : Exception?
      File.delete(path)
      nil
    rescue e : File::NotFoundError
      nil
    rescue e
      e
    end
  end
end
