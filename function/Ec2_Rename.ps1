function Rename-Ec2
{
    [Alias('ec2_rn')]
    [CmdletBinding(DefaultParameterSetName = 'InstanceName', SupportsShouldProcess)]
    param (
        [Parameter(ParameterSetName = 'InstanceId', Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [string]
        $InstanceId,

        [Parameter(ParameterSetName = 'InstanceName', Mandatory, Position = 0)]
        [string]
        $InstanceName,

        [Parameter(Mandatory, Position = 1)]
        [string]
        $NewName
    )

    BEGIN
    {
        # For easy pick up.
        $_param_set = $PSCmdlet.ParameterSetName
    }

    PROCESS
    {
        # Use snake_case.
        $_instance_id   = $InstanceId
        $_instance_name = $InstanceName
        $_new_name      = $NewName

        # Configure the filter to query the Instance.
        $_filter_name  = $_param_set -eq 'InstanceId' ? 'instance-id' : 'tag:Name'
        $_filter_value = $_param_set -eq 'InstanceId' ? $_instance_id : $_instance_name

        $_filter = [Amazon.EC2.Model.Filter]@{
            Name   = $_filter_name
            Values = $_filter_value
        }

        # Query the list of Instances to rename first.
        try {
            $_ec2_list = Get-EC2Instance -Verbose:$false -Filter $_filter | Select-Object -ExpandProperty Instances
        }
        catch {
            # Remove caught exception emitted into $Error list.
            Pop-ErrorRecord $_

            # Report error as non-terminating.
            $PSCmdlet.WriteError($_)

            # Exit early.
            return
        }

        # If no Instances matched the filter value, exit early.
        if (-not $_ec2_list)
        {
            Write-Error "No Instances were found for '$_filter_value'."
            return
        }

        # Loop through each Instance to perform the renaming.
        $_ec2_list | ForEach-Object {

            # Generate a friendly display string for the Instance.
            $_format_ec2 = $_ | Get-ResourceString `
                -IdPropertyName 'InstanceId' -TagPropertyName 'Tags' -StringFormat IdAndName -PlainText

            if ($PSCmdlet.ShouldProcess($_format_ec2, 'Rename EC2 Instance'))
            {
                try {
                    New-EC2Tag -Verbose:$false -Tag @{Key = 'Name'; Value = $_new_name} $_.InstanceId
                }
                catch {
                    # Remove caught exception emitted into $Error list.
                    Pop-ErrorRecord $_

                    # Report error as non-terminating.
                    $PSCmdlet.WriteError($_)
                }
            }
        }
    }
}