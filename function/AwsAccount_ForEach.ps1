function ForEach-AwsAccount
{
    [CmdletBinding()]
    [Alias('aws_foreach')]
    param (
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName )]
        [string[]]
        $ProfileName,

        [Parameter(Position = 1)]
        [scriptblock]
        $Map,

        [switch]
        $AddAwsAccountProperty
    )

    BEGIN
    {
        $_profile_name_list = [System.Collections.Generic.List[string]]::new()
        $_cmdlet_name = $PSCmdlet.MyInvocation.MyCommand.Name

        if (($_current_profile = Get-AWSCredential))  {
            $_current_profile_account_id = $_current_profile.AccountId
            $_matched_credential_list = Get-AWSCredential -ListProfileDetail | ForEach-Object {
                $_profile = Get-AWSCredential $_.ProfileName
                $_profile | Add-Member ProfileName $_.ProfileName
                $_profile
            } | Where-Object AccountId -eq $_current_profile_account_id

            # When there are more than one profile using this AWS Account ID,
            # We don't know which one is being used right,
            # So we will not be able to restore it back to the shell default.
            if ($_matched_credential_list.Count -eq 1) {
                $_restore_profile = $_matched_credential_list[0].ProfileName
            }
            else {
                Write-Warning 'Current shell credential will be cleared after running this cmdlet.'
            }
        }
    }

    PROCESS
    {
        $_profile_name_list.AddRange($ProfileName)
    }

    END
    {
        $_map                      = $Map
        $_add_aws_account_property = $AddAwsAccountProperty.IsPresent

        try {
            foreach ($_profile_name in $_profile_name_list)
            {
                Write-Message -Progress $_cmdlet_name "Processing Profile `"$($_profile_name)`"."
                Set-AWSCredential $_profile_name
                $_results = & $_map
                if ($_add_aws_account_property){
                    $_account_info  = Get-ACCTAccountInformation -Verbose:$false
                    $_account_value = "$($_account_info.AccountId) | $($_account_info.AccountName)"
                    foreach ($_item in $_results) {
                        $_item | Add-Member 'AwsAccount' $_account_value
                    }
                }
                $_results
            }
        } catch {
            # Remove caught exception emitted into $Error list.
            Pop-ErrorRecord $_

            # Re-throw caught exception.
            $PSCmdlet.ThrowTerminatingError($_)
        } finally {
            if ($_restore_profile) {
                Set-AWSCredential $_restore_profile
            } else {
                Clear-AWSCredential
            }
        }
    }
}