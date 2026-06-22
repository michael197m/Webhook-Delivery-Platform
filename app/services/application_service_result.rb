class ApplicationServiceResult
  attr_reader :data, :error, :metadata

  def self.success(data: nil, metadata: {})
    new(success: true, data: data, metadata: metadata)
  end

  def self.failure(error:, data: nil, metadata: {})
    new(success: false, error: error, data: data, metadata: metadata)
  end

  def initialize(success:, data: nil, error: nil, metadata: {})
    @success = success
    @data = data
    @error = error
    @metadata = metadata
  end

  def success?
    @success
  end

  def failure?
    !success?
  end
end
