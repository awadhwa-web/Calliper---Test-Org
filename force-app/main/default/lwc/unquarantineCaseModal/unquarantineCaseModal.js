import { LightningElement, api, wire } from 'lwc';
import { CloseActionScreenEvent } from "lightning/actions";
import { getObjectInfo } from 'lightning/uiObjectInfoApi';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { getRecord, updateRecord, deleteRecord } from "lightning/uiRecordApi";
import fetchActiveQueues from '@salesforce/apex/CaseFilterController.fetchQueues';
import fetchActiveUsers from '@salesforce/apex/CaseFilterController.fetchActiveUsers';
import CASE_OBJECT from '@salesforce/schema/Case';
import CASESUBJECT_FIELD from "@salesforce/schema/Case.Subject";
import CASEFILTER_FIELD from "@salesforce/schema/Case.Case_Filter__c";

export default class UnquarantineCaseModal extends LightningElement {

    @api recordId;
    recordType;
    recordTypes = [];
    activeItems = [];
    autoCompleteOptions = [];
    selectedItem = 'user';
    searchPlaceholder = 'Search User...';
    selectedItemId = '';
    deleteSelection = 'yes';
    isLoading = true;
    openModal = false;
    showCombobox = false;
    deleteCF = true;
    caseSubject;
    caseFilterRecordId;
    selectedSearchItem;
    error;

    @wire(getRecord, { recordId: "$recordId", fields: [CASESUBJECT_FIELD, CASEFILTER_FIELD] })
    caseRecord({ error, data }) {
        if (data) {
            this.caseSubject = data.fields.Subject.value;
            this.caseFilterRecordId = data.fields.caliper__Case_Filter__c.value;
        }
        if (error) {
            console.log('Error ', error);
        }
    }

    @wire(getObjectInfo, { objectApiName: CASE_OBJECT })
    objectInfo({ error, data }) {
        if (data) {
            this.recordTypes = data.recordTypeInfos
                ? Object.keys(data.recordTypeInfos)
                    .map(recordTypeId => {
                        const recordType = data.recordTypeInfos[recordTypeId];
                        return {
                            label: recordType.name,
                            value: recordTypeId
                        };
                    })
                    .filter(recordType =>
                        (recordType.label.toLowerCase() !== 'quarantine' && recordType.label.toLowerCase() !== 'master')
                    )
                : [];

            this.recordType = this.recordTypes.length > 0 ? this.recordTypes[0].value : '';
        } else if (error) {
            this.error = error;
            console.error(error);
        }
    }

    connectedCallback() {
        this.fetchUsers();
        this.openModal = true;
    }

    get deleteOptions() {
        return [
            { 'label': 'Yes', 'value': 'yes' },
            { 'label': 'No', 'value': 'no' }
        ]
    }

    handleMenuSelect(event) {
        const selectedValue = event.detail.value;
        this.selectedSearchItem = '';
        if (selectedValue === 'user') {
            this.searchPlaceholder = 'Search User...';
            this.fetchUsers();
        } else if (selectedValue === 'queue') {
            this.searchPlaceholder = 'Search Queue...';
            this.fetchQueues();
        }
    }

    async fetchUsers() {
        try {
            const users = await fetchActiveUsers();
            this.activeItems = users;
            this.isLoading = false;
        } catch (error) {
            console.error('Error fetching users:', error);
        }
    }

    async fetchQueues() {
        try {
            const queues = await fetchActiveQueues();
            this.activeItems = queues;
        } catch (error) {
            console.error('Error fetching queues:', error);
        }
    }


    handleInputChange(event) {
        const inputVal = event.target.value;
        const allItemData = this.activeItems;
        this.selectedItemId = '';

        this.autoCompleteOptions = inputVal
            ? allItemData.filter(user => user.Name.toLowerCase().includes(inputVal.toLowerCase()))
            : [];
        this.showCombobox = this.autoCompleteOptions.length ? true : false;
        if (this.showCombobox) {
            this.template.querySelector('.slds-combobox.slds-dropdown-trigger.slds-dropdown-trigger_click')?.classList.add('slds-is-open');
            this.template.querySelector('.slds-combobox.slds-dropdown-trigger.slds-dropdown-trigger_click')?.focus();
        }
    }

    /* eslint-disable @lwc/lwc/no-async-operation */
    handleOnBlur() {
        setTimeout(() => {
        }, 300);
    }
/* eslint-enable @lwc/lwc/no-async-operation */

    handleOptionClick(event) {
        this.selectedItemId = event.currentTarget.dataset.id;
        const itemArray = this.activeItems;
        const selectedItem = itemArray.filter(user => user.Id === this.selectedItemId);
        this.selectedSearchItem = selectedItem[0].Name
        this.showCombobox = false;
    }

    handleRecordTypeChange(event) {
        this.recordType = event.detail.value;
    }

    handlecasefilterDeletionChange(event) {
        this.deleteCF = (event.detail.value === 'yes');
    }

    handleCancel() {
        this.openModal = false;
        this.dispatchEvent(new CloseActionScreenEvent());
    }

    async handleSave() {
        // build the fields to be updated
        const fields = {
            Id: this.recordId,
            RecordTypeId: this.recordType,
            OwnerId: this.selectedItemId,
            Subject: 'Unquarantined: ' + this.caseSubject,
            caliper__Case_Filter__c: null
        };
        const recordInput = { fields };
        let message = 'Case updated';
        // delete the CF record if User opted Yes, skip otherwise
        if (this.deleteCF) {
            const recordId = this.caseFilterRecordId;
            await deleteRecord(recordId)
                .then(() => {
                    message += ' and Case Filter Record deleted';
                });
        }
        // update the Case record and refresh
        await updateRecord(recordInput)
            .then(() => {
                message += ' successfully';
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: "Success",
                        message: message,
                        variant: "success",
                    }),
                );
            })
            .catch((error) => {
                console.log('Error:::: ', error);
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: "Error updating record",
                        message: error.body.message,
                        variant: "error",
                    }),
                );
            }).finally(() => {
                this.openModal = false;
            })
        this.dispatchEvent(new CloseActionScreenEvent());
    }
}