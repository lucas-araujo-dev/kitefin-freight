# frozen_string_literal: true

require 'csv'
require 'digest'
require 'kitefin/raw_store'
require 'kitefin/sources/erp'

module Kitefin
  module Sources
    # Nightly export. A file is stored as one delivery per line, each carrying the
    # header, so a renamed column is seen in every row.
    module CSV
      OPTIONAL = ->(value) { value.nil? || ERP::TEXT.call(value) }
      AMOUNT = ERP::FIELDS.fetch('amount')
      FIELDS = {
        'shipment_key' => ERP::FIELDS.fetch('shipment_key'),
        'status' => OPTIONAL, 'shipped_on' => ERP::DATE, 'delivered_on' => ERP::DATE, 'amount' => AMOUNT,
        'customer_name' => OPTIONAL, 'contact' => OPTIONAL, 'address' => OPTIONAL
      }.freeze

      # Stores every row and returns the raw delivery ids, ready to be processed.
      # shortcut: one row per line, so a quoted field cannot span lines; revisit
      # when a real export has one.
      def self.load(path, db: DB.default)
        batch_seq = File.basename(path)[/_(\d{1,9})\.csv\z/, 1]
        raise ArgumentError, "no batch sequence in #{File.basename(path)}" unless batch_seq

        header, *rows = File.binread(path).lines(chomp: true)
        db.transaction do
          rows.reject(&:empty?).map do |row|
            RawStore.append(source: 'csv', payload: "#{header}\n#{row}", batch_seq: batch_seq.to_i, db: db)
          end
        end
      end

      # Returns [event, nil], or [nil, reason]. The content is the row's identity
      # and the batch sequence its version.
      def self.parse(payload, batch_seq)
        return [nil, 'missing batch sequence'] unless batch_seq

        data, reason = read(payload)
        return [nil, reason] if reason

        key = ShipmentKey.normalize(data.delete('shipment_key'))
        attributes = FIELDS.keys.drop(1).to_h { |name| [name.to_sym, data[name]] }
        hash = Digest::SHA256.hexdigest(JSON.generate([key, *attributes.values]))
        [ERP::Event.new(hash, batch_seq, key, attributes), nil]
      end

      def self.read(payload)
        text = String.new(payload, encoding: Encoding::UTF_8).delete_prefix("\uFEFF")
        return [nil, 'not UTF-8'] unless text.valid_encoding?

        header, row = text.split("\n", 2).map { |line| ::CSV.parse_line(line) }
        check(header, row)
      rescue ::CSV::MalformedCSVError
        [nil, 'malformed CSV'] # The parser message quotes the row.
      end

      def self.check(header, row)
        return [nil, 'wrong number of columns'] unless header && row && header.size == row.size
        return [nil, 'repeated column'] unless header.uniq == header

        # A blank cell is a gap, quoted or not.
        cells = row.map { |cell| cell unless cell.to_s.strip.empty? }
        Schema.check(header.zip(cells).to_h, FIELDS)
      end
      private_class_method :read, :check
    end
  end
end
