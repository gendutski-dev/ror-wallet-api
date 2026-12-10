# frozen_string_literal: true

class ServiceResult
  attr_reader :record, :error_code, :message, :details

  def self.success(record, created: true)
    new(record: record, created: created)
  end

  def self.failure(error_code, message, details: {})
    new(error_code: error_code, message: message, details: details)
  end

  def initialize(record: nil, created: false, error_code: nil, message: nil, details: {})
    @record     = record
    @created    = created
    @error_code = error_code
    @message    = message
    @details    = details
  end

  def success? = @error_code.nil?
  def failure? = !success?

  # true -> new transaction created (HTTP 201)
  # false -> idempotent results / replay (HTTP 200)
  def created? = success? && @created

  def errors = success? ? [] : [ message ]
end
