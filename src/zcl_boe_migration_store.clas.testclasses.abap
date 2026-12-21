*"* use this source file for your ABAP unit test classes

"! <p class="shorttext" lang="EN">The store against the business object</p>
"! Drives the real business object over doubled tables: what matters here is
"! that the store and the actions of the run understand each other. Every
"! commit goes to the doubles.
"! @testing BDEF:ZR_BoEMigrationRun
CLASS ltc_migration_store DEFINITION FINAL
  FOR TESTING RISK LEVEL HARMLESS DURATION SHORT.

  PRIVATE SECTION.
    TYPES runs TYPE STANDARD TABLE OF ztboe_run WITH EMPTY KEY.
    TYPES cheques TYPE STANDARD TABLE OF ztboe_item WITH EMPTY KEY.

    CONSTANTS run_uuid TYPE sysuuid_x16 VALUE '000000000000000000000000000000A0'.
    CONSTANTS ready_uuid TYPE sysuuid_x16 VALUE '000000000000000000000000000000A1'.
    CONSTANTS failed_uuid TYPE sysuuid_x16 VALUE '000000000000000000000000000000A2'.
    CONSTANTS migrated_uuid TYPE sysuuid_x16 VALUE '000000000000000000000000000000A3'.
    "! Message of ZBOE about a run that is not queued.
    CONSTANTS not_waiting TYPE symsgno VALUE '081'.

    CLASS-DATA cds_environment TYPE REF TO if_cds_test_environment.
    CLASS-DATA draft_environment TYPE REF TO if_osql_test_environment.

    DATA cut TYPE REF TO zif_boe_migration_store.

    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    METHODS setup.
    METHODS teardown.

    "! Puts a run with three cheques into the doubles: one ready, one failed, one migrated.
    "!
    "! @parameter status | Status of the run
    METHODS given_run
      IMPORTING status TYPE zboe_run_status.

    METHODS given_queued_then_open_cheques FOR TESTING RAISING cx_static_check.
    METHODS given_queued_then_in_process   FOR TESTING RAISING cx_static_check.
    METHODS given_open_run_then_refused    FOR TESTING RAISING cx_static_check.
    METHODS given_document_then_stored     FOR TESTING RAISING cx_static_check.
    METHODS given_message_then_stored      FOR TESTING RAISING cx_static_check.
    METHODS when_finished_then_status      FOR TESTING RAISING cx_static_check.

ENDCLASS.


CLASS ltc_migration_store IMPLEMENTATION.

  METHOD class_setup.
    cds_environment = cl_cds_test_environment=>create_for_multiple_cds(
                          i_for_entities = VALUE #( ( i_for_entity               = 'ZR_BOEMIGRATIONRUN'
                                                      i_select_base_dependencies = abap_true )
                                                    ( i_for_entity               = 'ZR_BOEMIGRATIONITEM'
                                                      i_select_base_dependencies = abap_true )
                                                    ( i_for_entity               = 'ZR_BOEMIGRATIONMESSAGE'
                                                      i_select_base_dependencies = abap_true ) ) ).

    draft_environment = cl_osql_test_environment=>create( VALUE #( ( 'ZTBOE_RUN_D' )
                                                                   ( 'ZTBOE_ITEM_D' )
                                                                   ( 'ZTBOE_MSG_D' ) ) ).
  ENDMETHOD.

  METHOD class_teardown.
    cds_environment->destroy( ).
    draft_environment->destroy( ).
  ENDMETHOD.

  METHOD setup.
    cds_environment->clear_doubles( ).
    draft_environment->clear_doubles( ).
    cut = NEW zcl_boe_migration_store( ).
  ENDMETHOD.

  METHOD teardown.
    ROLLBACK ENTITIES.
  ENDMETHOD.

  METHOD given_run.
    DATA runs TYPE runs.
    DATA cheques TYPE cheques.

    runs = VALUE #( ( run_uuid     = run_uuid
                      company_code = 'GR01'
                      posting_date = '20261231'
                      status       = status
                      item_count   = 3 ) ).
    cheques = VALUE #( run_uuid = run_uuid
                       ( item_uuid   = failed_uuid
                         row_number  = 3
                         boe_number  = 'B'
                         item_status = zif_boe_migration=>item_status-failed )
                       ( item_uuid   = ready_uuid
                         row_number  = 2
                         boe_number  = 'A'
                         item_status = zif_boe_migration=>item_status-ready )
                       ( item_uuid   = migrated_uuid
                         row_number  = 4
                         boe_number  = 'C'
                         item_status = zif_boe_migration=>item_status-migrated ) ).

    cds_environment->insert_test_data( runs ).
    cds_environment->insert_test_data( cheques ).
  ENDMETHOD.

  METHOD given_queued_then_open_cheques.
    " ARRANGE
    given_run( zif_boe_migration=>run_status-queued ).

    " ACT
    DATA(batch) = cut->start( run_uuid ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = batch-company_code
                                        exp = 'GR01'
                                        msg = `The cheques are posted in the company code of the run` ).
    cl_abap_unit_assert=>assert_equals( act = lines( batch-cheques )
                                        exp = 2
                                        msg = `A cheque that is migrated is not handed out again` ).
    cl_abap_unit_assert=>assert_equals( act = batch-cheques[ 1 ]-posting_id
                                        exp = ready_uuid
                                        msg = `The cheques come in the order of the file, known by their own key` ).
    cl_abap_unit_assert=>assert_false( act = batch-cheques[ 1 ]-is_retry
                                       msg = `A cheque that is ready was never tried` ).
    cl_abap_unit_assert=>assert_true( act = batch-cheques[ 2 ]-is_retry
                                      msg = `A cheque that failed may have a document` ).
  ENDMETHOD.

  METHOD given_queued_then_in_process.
    " ARRANGE
    given_run( zif_boe_migration=>run_status-queued ).

    " ACT
    cut->start( run_uuid ).

    " ASSERT
    SELECT SINGLE FROM zr_boemigrationrun
      FIELDS status
      WHERE runuuid = @run_uuid
      INTO @DATA(status).
    cl_abap_unit_assert=>assert_equals( act = status
                                        exp = zif_boe_migration=>run_status-in_process
                                        msg = `The run shows that the job has started, also to other sessions` ).
  ENDMETHOD.

  METHOD given_open_run_then_refused.
    " ARRANGE
    given_run( zif_boe_migration=>run_status-open ).

    " ACT
    TRY.
        cut->start( run_uuid ).
        cl_abap_unit_assert=>fail( msg = `A run that nobody queued must not be processed` ).
      CATCH zcx_boe_migration INTO DATA(refused).
        " ASSERT
        cl_abap_unit_assert=>assert_equals( act = refused->if_t100_message~t100key-msgno
                                            exp = not_waiting
                                            msg = `The exception says why the run was refused` ).
    ENDTRY.
  ENDMETHOD.

  METHOD given_document_then_stored.
    " ARRANGE
    given_run( zif_boe_migration=>run_status-queued ).
    cut->start( run_uuid ).

    " ACT
    cut->zif_boe_migration_listener~after_cheque( VALUE #( posting_id = ready_uuid
                                                           status     = zif_boe_migration=>item_status-migrated
                                                           document   = VALUE #( accounting_document = '1400000001'
                                                                                 fiscal_year         = '2026' ) ) ).

    " ASSERT
    SELECT SINGLE FROM zr_boemigrationitem
      FIELDS itemstatus, accountingdocument, fiscalyear
      WHERE itemuuid = @ready_uuid
      INTO @DATA(cheque).
    cl_abap_unit_assert=>assert_equals( act = cheque-itemstatus
                                        exp = zif_boe_migration=>item_status-migrated
                                        msg = `The status of the cheque is saved` ).
    cl_abap_unit_assert=>assert_equals( act = cheque-accountingdocument
                                        exp = '1400000001'
                                        msg = `The document of the cheque is saved` ).
    cl_abap_unit_assert=>assert_equals( act = cheque-fiscalyear
                                        exp = '2026'
                                        msg = `The fiscal year belongs to the key of the document` ).
  ENDMETHOD.

  METHOD given_message_then_stored.
    " ARRANGE
    given_run( zif_boe_migration=>run_status-queued ).
    cut->start( run_uuid ).

    " ACT
    cut->zif_boe_migration_listener~after_cheque(
      VALUE #( posting_id = ready_uuid
               status     = zif_boe_migration=>item_status-failed
               messages   = VALUE #( ( id = 'ZBOE' number = '020' severity = 'A' ) ) ) ).

    " ASSERT
    SELECT FROM zr_boemigrationmessage
      FIELDS runuuid, severity, messagenumber, messagetext
      WHERE itemuuid = @ready_uuid
      ORDER BY messageuuid
      INTO TABLE @DATA(messages).
    cl_abap_unit_assert=>assert_equals( act = lines( messages )
                                        exp = 1
                                        msg = `The message is saved with its cheque` ).
    cl_abap_unit_assert=>assert_equals( act = messages[ 1 ]-severity
                                        exp = zif_boe_migration=>severity-error
                                        msg = `Whatever stops a cheque is an error to the user` ).
    cl_abap_unit_assert=>assert_equals( act = messages[ 1 ]-runuuid
                                        exp = run_uuid
                                        msg = `A message knows its run: the run is its lock master` ).
    cl_abap_unit_assert=>assert_not_initial( act = messages[ 1 ]-messagetext
                                             msg = `The user reads a text, not a number` ).
  ENDMETHOD.

  METHOD when_finished_then_status.
    " ARRANGE
    given_run( zif_boe_migration=>run_status-queued ).
    cut->start( run_uuid ).

    " ACT
    cut->finish( ).

    " ASSERT
    SELECT SINGLE FROM zr_boemigrationrun
      FIELDS status, migratedcount
      WHERE runuuid = @run_uuid
      INTO @DATA(run).
    cl_abap_unit_assert=>assert_equals( act = run-status
                                        exp = zif_boe_migration=>run_status-completed_with_errors
                                        msg = `Cheques without a document are left` ).
    cl_abap_unit_assert=>assert_equals( act = run-migratedcount
                                        exp = 1
                                        msg = `The run counts its migrated cheques` ).
  ENDMETHOD.

ENDCLASS.
