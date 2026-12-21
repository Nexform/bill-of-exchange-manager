"! <p class="shorttext synchronized" lang="EN">Reads a migration run and stores what became of it</p>
"! Works on the business object ZR_BoEMigrationRun as a consumer, through
"! actions that its service does not offer, and commits after every change:
"! posting a document commits on its own and must not find changes pending.
CLASS zcl_boe_migration_store DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES zif_boe_migration_store.

  PRIVATE SECTION.
    "! The run that is being processed.
    DATA run_uuid TYPE sysuuid_x16.

    METHODS open_cheques
      RETURNING VALUE(result) TYPE zif_boe_migration_processor=>batch
      RAISING   zcx_boe_migration.

    "! Stores status and document of a cheque; messages of an earlier posting are dropped.
    METHODS store_result
      IMPORTING outcome TYPE zif_boe_migration_processor=>outcome
      RAISING   zcx_boe_migration.

    METHODS store_messages
      IMPORTING outcome TYPE zif_boe_migration_processor=>outcome
      RAISING   zcx_boe_migration.

    "! A run knows errors and warnings only.
    METHODS severity_of
      IMPORTING message       TYPE zif_boe_posting=>message
      RETURNING VALUE(result) TYPE zboe_severity.

    METHODS text_of
      IMPORTING message       TYPE zif_boe_posting=>message
      RETURNING VALUE(result) TYPE zboe_message_text.

    "! Reports why the business object did not hand out the run.
    "!
    "! @parameter reason            | Its message, for example about a lock; unbound when it gave none
    "! @raising   zcx_boe_migration | Always
    METHODS raise_refused
      IMPORTING reason TYPE REF TO if_abap_behv_message
      RAISING   zcx_boe_migration.

    METHODS commit
      RAISING zcx_boe_migration.

    "! Takes back what is pending and reports that the run could not be saved.
    METHODS reject
      RAISING zcx_boe_migration.

ENDCLASS.



CLASS zcl_boe_migration_store IMPLEMENTATION.

  METHOD zif_boe_migration_store~start.
    me->run_uuid = run_uuid.

    MODIFY ENTITIES OF zr_boemigrationrun
           ENTITY run
           EXECUTE startprocessing FROM VALUE #( ( %is_draft = if_abap_behv=>mk-off
                                                   runuuid   = run_uuid ) )
           FAILED DATA(failed)
           REPORTED DATA(reported).

    IF failed IS NOT INITIAL.
      ROLLBACK ENTITIES.
      raise_refused( VALUE #( reported-run[ 1 ]-%msg OPTIONAL ) ).
    ENDIF.

    commit( ).
    result = open_cheques( ).
  ENDMETHOD.

  METHOD zif_boe_migration_store~finish.
    MODIFY ENTITIES OF zr_boemigrationrun
           ENTITY run
           EXECUTE finishprocessing FROM VALUE #( ( %is_draft = if_abap_behv=>mk-off
                                                    runuuid   = run_uuid ) )
           FAILED DATA(failed).

    IF failed IS NOT INITIAL.
      reject( ).
    ENDIF.

    commit( ).
  ENDMETHOD.

  METHOD zif_boe_migration_listener~before_posting.
    store_result( VALUE #( posting_id = posting_id
                           status     = zif_boe_migration=>item_status-in_process ) ).
    commit( ).
  ENDMETHOD.

  METHOD zif_boe_migration_listener~after_cheque.
    store_result( outcome ).
    store_messages( outcome ).
    commit( ).
  ENDMETHOD.

  METHOD open_cheques.
    READ ENTITIES OF zr_boemigrationrun
         ENTITY run
         FIELDS ( companycode postingdate )
         WITH VALUE #( ( %is_draft = if_abap_behv=>mk-off
                         runuuid   = run_uuid ) )
         RESULT DATA(runs)
         ENTITY run BY \_items
         " a cheque is posted with everything the file says about it
         ALL FIELDS
         WITH VALUE #( ( %is_draft = if_abap_behv=>mk-off
                         runuuid   = run_uuid ) )
         RESULT DATA(items)
         FAILED DATA(failed).

    IF failed IS NOT INITIAL.
      reject( ).
    ENDIF.

    SORT items BY rownumber.

    result = VALUE #(
      company_code = runs[ 1 ]-companycode
      posting_date = runs[ 1 ]-postingdate
      cheques      = VALUE #( FOR item IN items
                              WHERE ( itemstatus <> zif_boe_migration=>item_status-migrated )
                              ( posting_id = item-itemuuid
                                is_retry   = xsdbool( item-itemstatus <> zif_boe_migration=>item_status-ready )
                                item       = VALUE #( row_number          = item-rownumber
                                                      boe_number          = item-boenumber
                                                      customer            = item-customer
                                                      amount              = item-amount
                                                      currency            = item-currency
                                                      due_date            = item-duedate
                                                      issue_date          = item-issuedate
                                                      target_status       = item-targetstatus
                                                      drawer_name         = item-drawername
                                                      drawee_bank_country = item-draweebankcountry
                                                      drawee_bank         = item-draweebank
                                                      drawee_bank_name    = item-draweebankname
                                                      drawee_account      = item-draweeaccount
                                                      house_bank          = item-housebank
                                                      house_bank_account  = item-housebankaccount
                                                      is_register_only    = item-isregisteronly
                                                      legacy_reference    = item-legacyreference
                                                      note                = item-note ) ) ) ).
  ENDMETHOD.

  METHOD store_result.
    MODIFY ENTITIES OF zr_boemigrationrun
           ENTITY item
           EXECUTE recordresult
           FROM VALUE #( ( %is_draft = if_abap_behv=>mk-off
                           itemuuid  = outcome-posting_id
                           %param    = VALUE #( itemstatus         = outcome-status
                                                accountingdocument = outcome-document-accounting_document
                                                fiscalyear         = outcome-document-fiscal_year ) ) )
           FAILED DATA(failed).

    IF failed IS NOT INITIAL.
      reject( ).
    ENDIF.
  ENDMETHOD.

  METHOD store_messages.
    IF outcome-messages IS INITIAL.
      RETURN.
    ENDIF.

    MODIFY ENTITIES OF zr_boemigrationrun
           ENTITY item
           CREATE BY \_messages
           AUTO FILL CID
           FIELDS ( runuuid severity messageid messagenumber messagevariable1 messagevariable2
                    messagevariable3 messagevariable4 messagetext )
           WITH VALUE #( ( %is_draft = if_abap_behv=>mk-off
                           itemuuid  = outcome-posting_id
                           %target   = VALUE #( FOR message IN outcome-messages
                                                ( %is_draft        = if_abap_behv=>mk-off
                                                  runuuid          = run_uuid
                                                  severity         = severity_of( message )
                                                  messageid        = message-id
                                                  messagenumber    = message-number
                                                  messagevariable1 = message-variable_1
                                                  messagevariable2 = message-variable_2
                                                  messagevariable3 = message-variable_3
                                                  messagevariable4 = message-variable_4
                                                  messagetext      = text_of( message ) ) ) ) )
           FAILED DATA(failed).

    IF failed IS NOT INITIAL.
      reject( ).
    ENDIF.
  ENDMETHOD.

  METHOD severity_of.
    result = COND #( WHEN message-severity CA zif_boe_posting=>blocking_severities
                     THEN zif_boe_migration=>severity-error
                     ELSE zif_boe_migration=>severity-warning ).
  ENDMETHOD.

  METHOD text_of.
    MESSAGE ID message-id TYPE zif_boe_migration=>severity-error NUMBER message-number
            WITH message-variable_1 message-variable_2 message-variable_3 message-variable_4
            INTO result.
  ENDMETHOD.

  METHOD raise_refused.
    IF reason IS NOT BOUND.
      reject( ).
    ENDIF.

    RAISE EXCEPTION TYPE zcx_boe_migration
      MESSAGE ID reason->if_t100_message~t100key-msgid
      TYPE zif_boe_migration=>severity-error
      NUMBER reason->if_t100_message~t100key-msgno
      WITH reason->if_t100_dyn_msg~msgv1 reason->if_t100_dyn_msg~msgv2
           reason->if_t100_dyn_msg~msgv3 reason->if_t100_dyn_msg~msgv4.
  ENDMETHOD.

  METHOD commit.
    COMMIT ENTITIES.
    IF sy-subrc <> 0.
      reject( ).
    ENDIF.
  ENDMETHOD.

  METHOD reject.
    ROLLBACK ENTITIES.
    RAISE EXCEPTION TYPE zcx_boe_migration MESSAGE e082(zboe).
  ENDMETHOD.

ENDCLASS.
