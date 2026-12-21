"! <p class="shorttext synchronized" lang="EN">Posts the cheques of a migration one by one</p>
"! Asks the posting adapter for every cheque: is there a document already, can
"! it be posted, post it. When the adapter raises, accounting may still have
"! posted - so the adapter is asked for the document before the cheque counts as
"! failed.
CLASS zcl_boe_migration_processor DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES zif_boe_migration_processor.

    "! @parameter posting_provider | Finds the posting adapter of the system
    METHODS constructor
      IMPORTING posting_provider TYPE REF TO zif_boe_posting_provider.

  PRIVATE SECTION.
    DATA posting_provider TYPE REF TO zif_boe_posting_provider.

    "! Posting adapter of the batch that is being processed.
    DATA adapter TYPE REF TO zif_boe_posting.
    "! Listener of the batch that is being processed.
    DATA listener TYPE REF TO zif_boe_migration_listener.

    METHODS usable_adapter
      RETURNING VALUE(result) TYPE REF TO zif_boe_posting.

    METHODS request_for
      IMPORTING batch         TYPE zif_boe_migration_processor=>batch
                cheque        TYPE zif_boe_migration_processor=>cheque
      RETURNING VALUE(result) TYPE zif_boe_posting=>request.

    METHODS outcome_of
      IMPORTING cheque        TYPE zif_boe_migration_processor=>cheque
                request       TYPE zif_boe_posting=>request
      RETURNING VALUE(result) TYPE zif_boe_migration_processor=>outcome
      RAISING   zcx_boe_migration.

    "! Looks for the document of an earlier attempt.
    METHODS earlier_outcome
      IMPORTING posting_id    TYPE sysuuid_x16
      RETURNING VALUE(result) TYPE zif_boe_migration_processor=>outcome.

    METHODS posted
      IMPORTING request       TYPE zif_boe_posting=>request
      RETURNING VALUE(result) TYPE zif_boe_migration_processor=>outcome
      RAISING   zcx_boe_migration.

    METHODS has_errors
      IMPORTING messages      TYPE zif_boe_posting=>messages
      RETURNING VALUE(result) TYPE abap_bool.

    "! The messages an adapter raised with; without any, the text of the exception.
    METHODS messages_of
      IMPORTING error         TYPE REF TO zcx_boe_posting
      RETURNING VALUE(result) TYPE zif_boe_posting=>messages.

ENDCLASS.



CLASS zcl_boe_migration_processor IMPLEMENTATION.

  METHOD constructor.
    me->posting_provider = posting_provider.
  ENDMETHOD.

  METHOD zif_boe_migration_processor~process.
    adapter      = usable_adapter( ).
    me->listener = COND #( WHEN listener IS BOUND
                           THEN listener
                           ELSE NEW lcl_silent_listener( ) ).

    LOOP AT batch-cheques INTO DATA(cheque).
      DATA(outcome) = outcome_of( cheque  = cheque
                                  request = request_for( batch  = batch
                                                         cheque = cheque ) ).
      me->listener->after_cheque( outcome ).
      INSERT outcome INTO TABLE result.
    ENDLOOP.
  ENDMETHOD.

  METHOD usable_adapter.
    TRY.
        result = posting_provider->posting( ).
      CATCH zcx_boe_adapter INTO DATA(unusable).
        " every cheque that needs a document reports the reason, so the user sees it
        result = NEW lcl_unusable_adapter( lcl_message=>of( unusable ) ).
    ENDTRY.
  ENDMETHOD.

  METHOD request_for.
    result = VALUE #( posting_id    = cheque-posting_id
                      bill          = CORRESPONDING #( cheque-item )
                      new_status    = cheque-item-target_status
                      posting_date  = batch-posting_date
                      " the document is the take-over; the date of the cheque itself is in the bill
                      document_date = batch-posting_date
                      is_migration  = abap_true ).

    result-bill-direction    = zif_boe_posting=>direction-receivable.
    result-bill-company_code = batch-company_code.
  ENDMETHOD.

  METHOD outcome_of.
    IF cheque-item-is_register_only = abap_true.
      result = VALUE #( posting_id = cheque-posting_id
                        status     = zif_boe_migration=>item_status-migrated ).
      RETURN.
    ENDIF.

    IF cheque-is_retry = abap_true.
      result = earlier_outcome( cheque-posting_id ).
      IF result-status <> zif_boe_migration=>item_status-failed.
        RETURN.
      ENDIF.
    ENDIF.

    result = posted( request ).
  ENDMETHOD.

  METHOD earlier_outcome.
    result-posting_id = posting_id.

    TRY.
        result-document = adapter->find_document( posting_id ).
        result-status   = COND #( WHEN result-document IS INITIAL
                                  THEN zif_boe_migration=>item_status-failed
                                  ELSE zif_boe_migration=>item_status-migrated ).
      CATCH zcx_boe_posting INTO DATA(unknown).
        " posting now could create a second document
        result-status   = zif_boe_migration=>item_status-in_process.
        result-messages = messages_of( unknown ).
    ENDTRY.
  ENDMETHOD.

  METHOD posted.
    DATA(findings) = adapter->check( request ).
    IF has_errors( findings ) = abap_true.
      result = VALUE #( posting_id = request-posting_id
                        status     = zif_boe_migration=>item_status-failed
                        messages   = findings ).
      RETURN.
    ENDIF.

    listener->before_posting( request-posting_id ).

    TRY.
        result = VALUE #( posting_id = request-posting_id
                          status     = zif_boe_migration=>item_status-migrated
                          document   = adapter->post( request )
                          messages   = findings ).
      CATCH zcx_boe_posting INTO DATA(error).
        result = earlier_outcome( request-posting_id ).
        IF result-status <> zif_boe_migration=>item_status-migrated.
          DATA(reasons) = messages_of( error ).
          INSERT LINES OF result-messages INTO TABLE reasons.
          result-messages = reasons.
        ENDIF.
    ENDTRY.
  ENDMETHOD.

  METHOD has_errors.
    LOOP AT messages TRANSPORTING NO FIELDS WHERE severity CA zif_boe_posting=>blocking_severities.
      result = abap_true.
      RETURN.
    ENDLOOP.
  ENDMETHOD.

  METHOD messages_of.
    result = COND #( WHEN error->messages IS NOT INITIAL
                     THEN error->messages
                     ELSE VALUE #( ( lcl_message=>of( error ) ) ) ).
  ENDMETHOD.

ENDCLASS.
