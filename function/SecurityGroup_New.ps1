<#
.SYNOPSIS
This cmdlet creates a new Security Group.

.PARAMETER VpcId
The -VpcId Parameter specifies the Security Group's VPC ID. You must specify either -VpcId or -VpcName.
See example 1.

.PARAMETER VpcName
The -VpcName Parameter specifies the Security Group's VPC Name. You must specify either -VpcId or -VpcName.
See example 2.

.PARAMETER Description
The -Description Parameter specifies the Security Group's Description. This parameter is mandatory.

.PARAMETER GroupName
The -GroupName Parameter specifies the Security Group Name. This Parameeter is mandatory.

.PARAMETER Name
The -Name Parameter specifies the Security Group's Tag Name.
If the -Tag Parameter also contains a "Name" key, it will be owritten with the -Name Parameter.

.PARAMETER Tag
The -Tag Parameter specifies a list of Tags to be added to the Security Group.
If the -Tag Parameter contains a "Name" key and the -Name Parameter is also specified,
it will be owritten with the -Name Parameter.

.EXAMPLE
Show-SecurityGroupRule -GroupName default

#>
function New-SecurityGroup
{
    [Alias('sg_add')]
    [CmdletBinding(SupportsShouldProcess)]
    param (
        [Parameter(ParameterSetName = 'VpcId', Mandatory, ValueFromPipelineByPropertyName)]
        [ValidatePattern('^vpc-[0-9a-f]{17}$', ErrorMessage = 'Invalid VpcId.')]
        $VpcId,

        [Parameter(ParameterSetName = 'VpcName', Mandatory)]
        [string]
        $VpcName,

        [Parameter(Mandatory)]
        [string]
        $GroupName,

        [Parameter(Mandatory)]
        [string]
        $Description,

        [Parameter(Position = 0)]
        [string]
        $Name,

        [Amazon.EC2.Model.Tag[]]
        $Tag
    )

    BEGIN
    {
        # For easy pick up.
        $_param_set = $PSCmdlet.ParameterSetName
    }

    PROCESS
    {
        # Use snake_case.
        $_vpc_id     = $VpcId
        $_vpc_name   = $VpcName
        $_group_name = $GroupName
        $_desc       = $Description
        $_name       = $Name
        $_tag        = $Tag

        # Configure the filter to query the VPC.
        $_filter_name  = $_param_set -eq 'VpcId' ? 'vpc-id' : 'tag:Name'
        $_filter_value = $_param_set -eq 'VpcId' ? $_vpc_id : $_vpc_name

        # Query the VPC to add the subnet first.
        try {
            $_vpc_list = Get-EC2Vpc -Verbose:$false -Filter @{Name = $_filter_name; Values = $_filter_value}
        }
        catch {
            # Remove caught exception emitted into $Error list.
            Pop-ErrorRecord $_

            # Report error as non-terminating.
            $PSCmdlet.WriteError($_)

            # Exit early.
            return
        }

        # If no VPC matched the filter value, exit early.
        if (-not $_vpc_list)
        {
            Write-Error "No VPC was found for '$_filter_value'."
            return
        }

        # If multiple VPC matched the filter value, exit early.
        if ($_vpc_list.Count -gt 1)
        {
            Write-Error "Multiple VPC was found for '$_filter_value'. It must matched exactly one VPC."
            return
        }

        # Save a reference to the filtered VPC.
        $_vpc = $_vpc_list[0]

        # Prepare TagSpecification parameter.
        $_make_tags_with_name    = { New-TagSpecification -ResourceType security-group -Tag $_tag -Name $_name}
        $_make_tags_without_name = { New-TagSpecification -ResourceType security-group -Tag $_tag }
        $_has_name               = $PSBoundParameters.ContainsKey('Name')
        $_tag_specification      = $_has_name ? (& $_make_tags_with_name) : (& $_make_tags_without_name)

        # Generate a friendly display string for the VPC.
        $_format_vpc = $_vpc | Get-ResourceString -IdPropertyName 'VpcId' -TagPropertyName 'Tags' -PlainText

        # Display What-If/Confirm prompt.
        if ($PSCmdlet.ShouldProcess($_format_vpc, 'Create New Security Group'))
        {
            # Invoke the API to create the new Security Group.
            try {
                $_new_sg_id = New-EC2SecurityGroup -Verbose:$false `
                    -TagSpecification $_tag_specification `
                    -GroupName $_group_name `
                    -Description $_desc `
                    -VpcId $_vpc.VpcId

                Write-Message -Output "|- GroupId: $_new_sg_id"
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