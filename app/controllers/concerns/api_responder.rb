module ApiResponder
  extend ActiveSupport::Concern

  # Kode error dari service -> HTTP status. Selain ini: 422.
  ERROR_STATUS = {
    reference_conflict:  :conflict,
    wallet_not_found:    :not_found,
    invalid_credentials: :unauthorized
  }.freeze

  included do
    rescue_from ActiveRecord::RecordNotFound do
      render_error(:not_found, "not_found", "Resource not found")
    end
    rescue_from ActionController::ParameterMissing do |e|
      render_error(:unprocessable_entity, "parameter_missing", "Missing parameter: #{e.param}")
    end
  end

  private

    def render_data(data, status: :ok)
      render json: { data: data }, status: status
    end

    def render_error(status, code, message, details = {})
      render json: { error: { code: code.to_s, message: message, details: details } }, status: status
    end

    # Service result contract: success?, record, errors, and (on failure) error_code.
    def render_service_error(result)
      code     = result.respond_to?(:error_code) && result.error_code ? result.error_code.to_sym : :validation_failed
      errors   = result.errors
      messages = errors.respond_to?(:full_messages) ? errors.full_messages : Array(errors).map(&:to_s)
      render_error(ERROR_STATUS.fetch(code, :unprocessable_entity), code, messages.to_sentence, { errors: messages })
    end

    # 201 for new transactions, 200 for idempotent results (same reference).
    def render_transaction_result(result)
      return render_service_error(result) unless result.success?

      render_data(serialize_transaction(result.record), status: result.created? ? :created : :ok)
    end

    def money(value)
      str = value.to_d.round(2).to_s("F")
      dot = str.index(".")
      dot ? str.ljust(dot + 3, "0") : "#{str}.00"
    end

    def serialize_wallet(wallet)
      {
        id:         wallet.id,
        owner_type: wallet.owner_type,
        owner_id:   wallet.owner_id,
        balance:    money(wallet.balance)
      }
    end

    def serialize_transaction(tx)
      {
        id:               tx.id,
        type:             tx.type,
        source_wallet_id: tx.source_wallet_id,
        target_wallet_id: tx.target_wallet_id,
        amount:           money(tx.amount),
        description:      tx.description,
        reference:        tx.reference,
        created_at:       tx.created_at.iso8601
      }
    end
end
